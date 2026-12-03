<?php

namespace App\Services\Video;

use Illuminate\Cache\RateLimiter;
use Illuminate\Contracts\Cache\LockTimeoutException;
use Illuminate\Contracts\Cache\Repository;
use Illuminate\Http\Exceptions\ThrottleRequestsException;
use Illuminate\Support\Facades\Cache;

/**
 * Limite de renovações forçadas de URL de reprodução por usuário + vídeo.
 *
 * A admissão (contar + decidir) roda sob um lock por usuário+vídeo: nem todo
 * driver incrementa de forma atômica (o `file` lê e depois grava), então
 * contar sem serializar deixaria requisições simultâneas passarem do teto.
 * O lock precisa de um driver com lock real (file/database/redis/array).
 */
final class PlaybackRefreshLimiter
{
    public const MAX_ATTEMPTS = 3;

    public const DECAY_SECONDS = 600;

    private const ADMISSION_LOCK_SECONDS = 5;

    private const ADMISSION_WAIT_SECONDS = 3;

    public function __construct(
        private readonly ?Repository $store = null,
        private readonly int $maxAttempts = self::MAX_ATTEMPTS,
        private readonly int $decaySeconds = self::DECAY_SECONDS,
    ) {}

    /** @throws ThrottleRequestsException quando passa do limite ou a admissão não obtém o lock */
    public function admit(int|string $userId, ?string $videoRef): void
    {
        $store = $this->store ?? Cache::store();
        $limiter = new RateLimiter($store);
        $key = 'playback-refresh:'.$userId.':'.hash('sha256', (string) $videoRef);

        try {
            $attempts = $store->lock($key.':admission', self::ADMISSION_LOCK_SECONDS)
                ->block(self::ADMISSION_WAIT_SECONDS, fn (): int => $limiter->hit($key, $this->decaySeconds));
        } catch (LockTimeoutException) {
            throw new ThrottleRequestsException(
                'Renovação de reprodução em andamento. Tente novamente em instantes.',
                headers: ['Retry-After' => 1],
            );
        }

        if ($attempts > $this->maxAttempts) {
            throw new ThrottleRequestsException(
                'Muitas renovações de reprodução. Tente novamente em instantes.',
                headers: ['Retry-After' => $limiter->availableIn($key)],
            );
        }
    }

    /** Quantas admissões já contadas para o par (uso em testes e diagnóstico). */
    public function attempts(int|string $userId, ?string $videoRef): int
    {
        $limiter = new RateLimiter($this->store ?? Cache::store());

        return (int) $limiter->attempts('playback-refresh:'.$userId.':'.hash('sha256', (string) $videoRef));
    }
}
