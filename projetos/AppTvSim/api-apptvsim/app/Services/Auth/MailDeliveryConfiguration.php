<?php

namespace App\Services\Auth;

class MailDeliveryConfiguration
{
    public function allowsDelivery(?string $name = null, array $visited = []): bool
    {
        $name ??= (string) config('mail.default');
        if ($name === '' || in_array($name, $visited, true)) {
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
                if (! is_string($child) || ! $this->allowsDelivery($child, [...$visited, $name])) {
                    return false;
                }
            }

            return true;
        }

        return in_array($transport, ['smtp', 'sendmail', 'mailgun', 'ses', 'ses-v2', 'postmark', 'resend'], true);
    }
}
