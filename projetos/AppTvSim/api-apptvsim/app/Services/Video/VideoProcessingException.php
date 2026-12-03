<?php

namespace App\Services\Video;

use RuntimeException;

class VideoProcessingException extends RuntimeException
{
    public function __construct(public readonly string $errorCode, string $message)
    {
        parent::__construct($message);
    }
}
