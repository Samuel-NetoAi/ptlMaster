<?php

namespace App\Services\Auth;

use App\Models\GoogleBrowserTransaction;
use App\Models\User;
use App\Notifications\GoogleLinkCodeNotification;
use App\Services\Auth\Social\JwksIdTokenVerifier;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;
use Throwable;

class GoogleBrowserAuthService
{
    public function available(): bool
    {
        return config('google_browser.enabled') && config('google_browser.client_id') && config('google_browser.client_secret');
    }

    public function start(string $challenge, string $device): array
    {
        $ticket = self::secret();
        $tx = GoogleBrowserTransaction::create([
            'id' => (string) Str::uuid(), 'challenge' => $challenge,
            'device_name' => substr(preg_replace('/[^A-Za-z0-9_\-]/', '', $device), 0, 60) ?: 'default',
            'ticket_hash' => hash('sha256', $ticket), 'expires_at' => now()->addMinutes(5),
        ]);

        return [
            'transaction_id' => $tx->id,
            'browser_url' => route('google.browser.start', ['ticket' => $ticket]),
            'expires_at' => $tx->expires_at->toIso8601String(),
        ];
    }

    /** Consume the bootstrap ticket before opening the Google authorization page. */
    public function open(string $ticket): array
    {
        return DB::transaction(function () use ($ticket) {
            $tx = GoogleBrowserTransaction::where('ticket_hash', hash('sha256', $ticket))->lockForUpdate()->first();
            if (! $tx || $tx->expires_at->isPast() || $tx->status !== 'created') {
                throw new BrowserAuthException('GOOGLE_FLOW_INVALID', 'Tentativa inválida ou expirada. Volte ao app e tente novamente.');
            }
            $state = self::secret();
            $nonce = self::secret();
            $tx->forceFill([
                'ticket_hash' => null, 'status' => 'authorizing',
                'state_hash' => hash('sha256', $state), 'nonce_hash' => hash('sha256', $nonce),
            ])->save();

            return [$tx->id, $state, 'https://accounts.google.com/o/oauth2/v2/auth?'.http_build_query([
                'client_id' => config('google_browser.client_id'),
                'redirect_uri' => config('google_browser.redirect_uri'),
                'response_type' => 'code', 'scope' => 'openid email profile',
                'state' => $state, 'nonce' => $nonce, 'prompt' => 'select_account',
            ], '', '&', PHP_QUERY_RFC3986)];
        });
    }

    /** The caller has already verified the browser-session binding. */
    public function callback(string $state, ?string $code, bool $denied): bool
    {
        $tx = DB::transaction(function () use ($state, $denied) {
            $tx = GoogleBrowserTransaction::where('state_hash', hash('sha256', $state))->lockForUpdate()->first();
            if (! $tx || $tx->status !== 'authorizing' || $tx->expires_at->isPast()) {
                throw new BrowserAuthException('GOOGLE_FLOW_INVALID', 'Tentativa inválida ou expirada.');
            }
            if ($denied) {
                $tx->erase('cancelled');
            } else {
                $tx->status = 'exchanging';
                $tx->save();
            }

            return $tx;
        });
        if ($denied) {
            return false;
        }

        try {
            if (! $code) {
                throw new \RuntimeException('missing_code');
            }
            $response = Http::asForm()->timeout(15)->post('https://oauth2.googleapis.com/token', [
                'code' => $code, 'client_id' => config('google_browser.client_id'),
                'client_secret' => config('google_browser.client_secret'),
                'redirect_uri' => config('google_browser.redirect_uri'), 'grant_type' => 'authorization_code',
            ]);
            $token = $response->json('id_token');
            if (! $response->successful() || ! is_string($token)) {
                throw new \RuntimeException('exchange_failed');
            }
            $claims = (new JwksIdTokenVerifier(
                'google', 'https://www.googleapis.com/oauth2/v3/certs',
                'https://accounts.google.com', [(string) config('google_browser.client_id')],
            ))->verify($token);
            if (! is_string($claims['nonce'] ?? null) || ! hash_equals($tx->nonce_hash, hash('sha256', $claims['nonce']))) {
                throw new \RuntimeException('invalid_nonce');
            }
            $email = $claims['email'] ?? null;
            if (! is_string($email) || ! filter_var($email, FILTER_VALIDATE_EMAIL) ||
                ! in_array($claims['email_verified'] ?? null, [true, 'true'], true)) {
                throw new \RuntimeException('unverified_email');
            }
            $identity = [
                'sub' => $claims['sub'], 'email' => $email,
                'name' => is_string($claims['name'] ?? null) ? mb_substr($claims['name'], 0, 255) : Str::before($email, '@'),
            ];
            DB::transaction(function () use ($tx, $identity) {
                $current = GoogleBrowserTransaction::lockForUpdate()->findOrFail($tx->id);
                if ($current->status === 'exchanging' && $current->expires_at->isFuture()) {
                    $current->forceFill(['identity' => $identity, 'status' => 'ready', 'state_hash' => null, 'nonce_hash' => null])->save();
                }
            });

            return true;
        } catch (Throwable) {
            DB::transaction(function () use ($tx) {
                $current = GoogleBrowserTransaction::lockForUpdate()->find($tx->id);
                if ($current && $current->status === 'exchanging') {
                    $current->error_code = 'GOOGLE_VERIFICATION_FAILED';
                    $current->erase('failed');
                }
            });
            // Never include the exception: HTTP responses may contain Google tokens.
            Log::warning('Google browser verification failed', ['transaction_id' => $tx->id, 'stage' => 'callback', 'code' => 'GOOGLE_VERIFICATION_FAILED']);

            return false;
        }
    }

    public function complete(string $id, string $verifier, ?string $linkCode, ?User $authenticated): JsonResponse
    {
        return DB::transaction(function () use ($id, $verifier, $linkCode, $authenticated) {
            $tx = $this->locked($id, $verifier);
            if (in_array($tx->status, ['created', 'authorizing', 'exchanging'], true)) {
                return response()->json(['data' => ['status' => 'pending']], 202);
            }
            $this->requireReady($tx);
            $identity = $tx->identity;
            $user = User::where('google_id', $identity['sub'])->lockForUpdate()->first();
            $created = false;
            if (! $user) {
                $user = User::whereRaw('LOWER(email) = ?', [mb_strtolower($identity['email'])])->lockForUpdate()->first();
                if ($user) {
                    if ($user->google_id !== null) {
                        return $this->error('GOOGLE_LINK_CONFLICT', 'Esta conta já está vinculada a outra identidade Google.', 409);
                    }
                    if ($user->is_banned) {
                        return $this->error('BANNED', 'Sua conta foi suspensa. Entre em contato com o suporte.', 403);
                    }
                    if (! $authenticated || $authenticated->id !== $user->id) {
                        if (! $linkCode) {
                            return $this->error('GOOGLE_LINK_REQUIRED', 'Confirme o código enviado ao e-mail da sua conta para vincular o Google.', 409);
                        }
                        if ($tx->link_attempts >= 5) {
                            $tx->erase('failed');

                            return $this->error('GOOGLE_LINK_LOCKED', 'Limite de tentativas atingido. Inicie o login novamente.', 429);
                        }
                        if (! $tx->link_code_hash || ! Hash::check($linkCode, $tx->link_code_hash)) {
                            $tx->increment('link_attempts');

                            return $this->error('GOOGLE_LINK_CODE_INVALID', 'Código inválido. Confira o e-mail recebido.', 422);
                        }
                    }
                } else {
                    $user = User::create(['name' => $identity['name'], 'email' => $identity['email']]);
                    $user->email_verified_at = now();
                    $created = true;
                }
                $user->google_id = $identity['sub'];
                $user->save();
            }
            if ($user->is_banned) {
                $tx->erase('failed');

                return $this->error('BANNED', 'Sua conta foi suspensa. Entre em contato com o suporte.', 403);
            }
            $user->tokens()->whereIn('name', ["access:{$tx->device_name}", "refresh:{$tx->device_name}"])->delete();
            $response = app(AuthSessionIssuer::class)->issue($user, $tx->device_name, $created ? 201 : 200);
            $tx->erase('consumed');

            return $response;
        }, 3);
    }

    public function sendLinkCode(string $id, string $verifier): void
    {
        [$user, $code] = DB::transaction(function () use ($id, $verifier) {
            $tx = $this->locked($id, $verifier);
            $this->requireReady($tx);
            if ($tx->link_attempts >= 5) {
                throw new BrowserAuthException('GOOGLE_LINK_LOCKED', 'Inicie o login novamente.', 429);
            }
            if ($tx->link_code_sent_at && $tx->link_code_sent_at->isAfter(now()->subMinute())) {
                throw new BrowserAuthException('GOOGLE_LINK_THROTTLED', 'Aguarde um minuto antes de reenviar.', 429);
            }
            $user = User::whereRaw('LOWER(email) = ?', [mb_strtolower($tx->identity['email'])])->first();
            if (! $user || $user->google_id !== null || $user->is_banned) {
                throw new BrowserAuthException('GOOGLE_LINK_UNAVAILABLE', 'Não foi possível vincular esta conta.', 409);
            }
            if (! $this->canDeliverMail((string) config('mail.default'))) {
                throw new BrowserAuthException('GOOGLE_LINK_MAIL_UNAVAILABLE', 'O envio de confirmação está indisponível. Tente novamente mais tarde.', 503);
            }
            $code = (string) random_int(100000, 999999);
            $tx->forceFill(['link_code_hash' => Hash::make($code), 'link_code_sent_at' => now()])->save();

            return [$user, $code];
        });
        try {
            $user->notify(new GoogleLinkCodeNotification($code));
        } catch (Throwable) {
            throw new BrowserAuthException('GOOGLE_LINK_MAIL_FAILED', 'Não foi possível enviar o código. Aguarde um minuto e tente novamente.', 503);
        }
    }

    public function cancel(string $id, string $verifier): void
    {
        DB::transaction(function () use ($id, $verifier) {
            $tx = $this->locked($id, $verifier);
            if ($tx->status !== 'consumed') {
                $tx->erase('cancelled');
            }
        });
    }

    private function canDeliverMail(string $name, array $visited = []): bool
    {
        if (in_array($name, $visited, true)) {
            return false;
        }
        $mailer = config('mail.mailers.'.$name, []);
        $transport = $mailer['transport'] ?? null;
        if (in_array($transport, ['failover', 'roundrobin'], true)) {
            $children = $mailer['mailers'] ?? [];
            if (! is_array($children) || $children === []) {
                return false;
            }
            foreach ($children as $child) {
                if (! is_string($child) || ! $this->canDeliverMail($child, [...$visited, $name])) {
                    return false;
                }
            }

            return true;
        }

        return in_array($transport, ['smtp', 'sendmail', 'mailgun', 'ses', 'ses-v2', 'postmark', 'resend'], true);
    }

    private function locked(string $id, string $verifier): GoogleBrowserTransaction
    {
        $tx = GoogleBrowserTransaction::lockForUpdate()->find($id);
        $challenge = rtrim(strtr(base64_encode(hash('sha256', $verifier, true)), '+/', '-_'), '=');
        if (! $tx || ! hash_equals($tx->challenge, $challenge)) {
            throw new BrowserAuthException('GOOGLE_FLOW_INVALID', 'Tentativa inválida. Inicie o login novamente.', 400);
        }
        if ($tx->expires_at->isPast()) {
            throw new BrowserAuthException('GOOGLE_FLOW_EXPIRED', 'O tempo para entrar terminou. Tente novamente.', 410);
        }

        return $tx;
    }

    private function requireReady(GoogleBrowserTransaction $tx): void
    {
        if ($tx->status === 'cancelled') {
            throw new BrowserAuthException('GOOGLE_FLOW_CANCELLED', 'Login com Google cancelado.', 409);
        }
        if ($tx->status !== 'ready' || ! $tx->identity) {
            throw new BrowserAuthException('GOOGLE_FLOW_FINISHED', 'A tentativa terminou. Inicie o login novamente.', 409);
        }
    }

    private function error(string $code, string $message, int $status): JsonResponse
    {
        return response()->json(['error' => ['code' => $code, 'message' => $message, 'details' => null]], $status);
    }

    private static function secret(): string
    {
        return rtrim(strtr(base64_encode(random_bytes(32)), '+/', '-_'), '=');
    }
}
