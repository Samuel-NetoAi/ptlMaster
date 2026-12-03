<?php

namespace App\Services\Auth;

use App\Models\PasswordResetCode;
use App\Models\User;
use App\Notifications\PasswordResetCodeNotification;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

class PasswordResetCodeBroker
{
    private const CODE_EXPIRE_MINUTES = 10;

    private const RESEND_THROTTLE_SECONDS = 60;

    private const MAX_ATTEMPTS = 5;

    public function sendCode(User $user): void
    {
        $existing = PasswordResetCode::find($user->email);

        // Já enviamos um código há pouco — não gera outro (evita spam de
        // e-mail e reduz a superfície de enumeração por timing).
        if ($existing && $existing->created_at?->diffInSeconds(now()) < self::RESEND_THROTTLE_SECONDS) {
            return;
        }

        $code = (string) random_int(100000, 999999);

        $codeHash = Hash::make($code);
        PasswordResetCode::updateOrCreate(
            ['email' => $user->email],
            [
                'code_hash' => $codeHash,
                'attempts' => 0,
                'expires_at' => now()->addMinutes(self::CODE_EXPIRE_MINUTES),
                'created_at' => now(),
            ],
        );

        try {
            $user->notify(new PasswordResetCodeNotification($code, self::CODE_EXPIRE_MINUTES));
        } catch (\Throwable $error) {
            // Não bloquear reenvio por um código que falhou no transporte.
            // Uma tentativa concorrente mais nova não deve ser apagada.
            PasswordResetCode::where('email', $user->email)->where('code_hash', $codeHash)->delete();

            throw $error;
        }
    }

    /**
     * @throws ValidationException quando o código é inválido, expirado ou já
     *                             estourou o limite de tentativas.
     */
    public function resetPassword(string $email, string $code, string $newPassword): void
    {
        $record = PasswordResetCode::find($email);

        if (! $record || $record->expires_at->isPast()) {
            throw $this->invalidCodeException();
        }

        // Código estourou as tentativas em uma verificação anterior — força
        // pedir um novo em vez de deixar o mesmo código ser testado para sempre.
        if ($record->attempts >= self::MAX_ATTEMPTS) {
            $record->delete();

            throw $this->invalidCodeException();
        }

        if (! Hash::check($code, $record->code_hash)) {
            $record->increment('attempts');

            throw $this->invalidCodeException();
        }

        $user = User::where('email', $email)->firstOrFail();
        $user->password = Hash::make($newPassword);
        $user->save();

        // Redefinir a senha derruba todas as sessões — inclusive a de quem
        // possa ter roubado a conta antes da vítima trocar a senha.
        $user->tokens()->delete();

        $record->delete();
    }

    private function invalidCodeException(): ValidationException
    {
        return ValidationException::withMessages([
            'code' => 'Código inválido ou expirado.',
        ]);
    }
}
