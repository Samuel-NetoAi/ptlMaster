<?php

namespace App\Notifications;

use Illuminate\Bus\Queueable;
use Illuminate\Notifications\Messages\MailMessage;
use Illuminate\Notifications\Notification;

class PasswordResetCodeNotification extends Notification
{
    use Queueable;

    public function __construct(
        public readonly string $code,
        public readonly int $expiresInMinutes,
    ) {}

    public function via(mixed $notifiable): array
    {
        return ['mail'];
    }

    public function toMail(mixed $notifiable): MailMessage
    {
        return (new MailMessage)
            ->subject('Seu código de redefinição de senha — TV SIM Brasil')
            ->line('Recebemos uma solicitação para redefinir a senha da sua conta.')
            ->line('Use o código abaixo no app para continuar:')
            ->line("**{$this->code}**")
            ->line("Esse código expira em {$this->expiresInMinutes} minutos.")
            ->line('Se você não fez essa solicitação, ignore este e-mail — sua senha continua a mesma.');
    }
}
