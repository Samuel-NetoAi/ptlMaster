<?php

namespace App\Services\Auth;

use RuntimeException;

class BrowserAuthException extends RuntimeException
{
    public function __construct(public readonly string $errorCode, string $message, public readonly int $status = 400)
    {
        parent::__construct($message);
    }
}
