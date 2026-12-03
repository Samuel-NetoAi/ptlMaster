<?php

namespace App\Mail;

use App\Models\AdminInvitation;
use Illuminate\Bus\Queueable;
use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;
use Illuminate\Queue\SerializesModels;

class AdminInvitationMail extends Mailable
{
    use Queueable, SerializesModels;

    public function __construct(
        public readonly AdminInvitation $invitation,
        public readonly string $plainToken,
    ) {}

    public function envelope(): Envelope
    {
        return new Envelope(subject: 'Convite para o painel administrativo — TV SIM Brasil');
    }

    public function content(): Content
    {
        $roleLabel = match ($this->invitation->role) {
            'super_admin' => 'Super Administrador',
            'editor' => 'Editor',
            'viewer' => 'Visualizador',
            default => $this->invitation->role,
        };

        $acceptUrl = rtrim(config('app.url'), '/')
            .'/api/auth/accept-invitation?token='.$this->plainToken;

        return new Content(
            view: 'emails.admin-invitation',
            with: [
                'invitedBy' => $this->invitation->invitedBy->name,
                'email' => $this->invitation->email,
                'roleLabel' => $roleLabel,
                'acceptUrl' => $acceptUrl,
                'expiresAt' => $this->invitation->expires_at->format('d/m/Y H:i'),
            ],
        );
    }
}
