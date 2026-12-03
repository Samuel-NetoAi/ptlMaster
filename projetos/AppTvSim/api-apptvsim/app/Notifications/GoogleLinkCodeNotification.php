<?php

namespace App\Notifications;

use Illuminate\Notifications\Messages\MailMessage;
use Illuminate\Notifications\Notification;

class GoogleLinkCodeNotification extends Notification
{
    public function __construct(public readonly string $code) {}

    public function via(mixed $notifiable): array
    {
        return ['mail'];
    }

    public function toMail(mixed $notifiable): MailMessage
    {
        return (new MailMessage)
            ->subject('Confirmar vínculo com Google — TV Sim Brasil')
            ->line('Use este código no TV Sim para vincular sua conta ao Google:')
            ->line("**{$this->code}**")
            ->line('O código vale somente para esta tentativa e expira em até cinco minutos.')
            ->line('Se você não solicitou este vínculo, ignore esta mensagem.');
    }
}
