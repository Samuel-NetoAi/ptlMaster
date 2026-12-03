<?php

namespace App\Http\Controllers;

use App\Services\Auth\BrowserAuthException;
use App\Services\Auth\GoogleBrowserAuthService;
use Illuminate\Http\Request;

class GoogleBrowserWebController extends Controller
{
    public function __construct(private readonly GoogleBrowserAuthService $flow) {}

    public function start(Request $request)
    {
        try {
            if (! $this->flow->available()) {
                throw new BrowserAuthException('GOOGLE_BROWSER_UNAVAILABLE', 'Login Google temporariamente indisponível.', 503);
            }
            $ticket = $request->query('ticket');
            if (! is_string($ticket) || ! preg_match('/^[A-Za-z0-9_-]{43}$/', $ticket)) {
                throw new BrowserAuthException('GOOGLE_FLOW_INVALID', 'Volte ao app e inicie uma nova tentativa.');
            }
            [$id, $state, $url] = $this->flow->open($ticket);
            $request->session()->regenerate();
            $request->session()->put('google_browser_binding', ['id' => $id, 'state_hash' => hash('sha256', $state)]);

            return redirect()->away($url)->withHeaders($this->headers());
        } catch (BrowserAuthException $e) {
            return $this->page($e->getMessage(), $e->status);
        }
    }

    public function callback(Request $request)
    {
        try {
            $state = $request->query('state');
            $binding = $request->session()->get('google_browser_binding');
            if (! is_string($state) || strlen($state) > 128 || ! is_array($binding) ||
                ! hash_equals($binding['state_hash'], hash('sha256', $state))) {
                throw new BrowserAuthException('GOOGLE_FLOW_INVALID', 'Não foi possível confirmar esta tentativa. Volte ao app e tente novamente.');
            }
            $request->session()->forget('google_browser_binding');
            $code = $request->query('code');
            $success = $this->flow->available() && $this->flow->callback($state, is_string($code) ? $code : null, $request->has('error'));

            $request->session()->flash('google_browser_confirmed', $success);

            // Redirect immediately: OAuth parameters must not remain on the result page.
            $request->session()->flash('google_browser_message', $success
                ? 'Google confirmado. Volte ao TV Sim para concluir o login.'
                : 'Não foi possível concluir. Volte ao app para tentar novamente.');

            return redirect()->route('google.browser.result')->withHeaders($this->headers());
        } catch (BrowserAuthException $e) {
            return $this->page($e->getMessage(), $e->status);
        }
    }

    public function result(Request $request)
    {
        return $this->page(
            $request->session()->get('google_browser_message', 'Volte ao TV Sim para continuar o login.'),
            confirmed: $request->session()->get('google_browser_confirmed') === true,
            failed: $request->session()->get('google_browser_confirmed') === false,
        );
    }

    public function complete()
    {
        return $this->page('Se o aplicativo não abriu, volte ao TV Sim manualmente para concluir o login.');
    }

    private function page(string $message, int $status = 200, bool $confirmed = false, bool $failed = false)
    {
        $returnUri = config('google_browser.return_uri');
        if (str_contains(strtolower(request()->userAgent() ?? ''), 'android')) {
            // Explicit package keeps this user-clicked return working even when
            // Android has not verified the HTTPS App Link for this installation.
            $returnUri = 'intent://api-streaming.tvsimbrasil.com.br/auth/google/complete'
                .'#Intent;scheme=https;package=com.tvsimbrasil.simplay;S.browser_fallback_url='
                .rawurlencode(config('google_browser.return_uri')).';end';
        }

        return response()->view('auth.google-browser', ['message' => $message, 'returnUri' => $returnUri, 'confirmed' => $confirmed, 'failed' => $failed || $status >= 400], $status)
            ->withHeaders($this->headers());
    }

    private function headers(): array
    {
        return [
            'Cache-Control' => 'no-store', 'Pragma' => 'no-cache', 'Referrer-Policy' => 'no-referrer',
            'X-Content-Type-Options' => 'nosniff',
            'Content-Security-Policy' => "default-src 'none'; img-src 'self'; font-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
        ];
    }
}
