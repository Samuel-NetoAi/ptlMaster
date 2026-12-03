<?php

namespace Tests\Feature;

use Illuminate\Cache\RateLimiter;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * Todo `throttle:` de routes/api.php depende do store configurado em
 * `cache.limiter`. Se esse store nao tiver incremento atomico, os tetos viram
 * decoracao — por isso a configuracao em si merece teste.
 */
class RateLimiterStoreTest extends TestCase
{
    use RefreshDatabase;

    public function test_limiter_nao_cai_em_store_sem_incremento_atomico(): void
    {
        // Guarda de regressao: sem a chave `limiter`, o RateLimiter herda o
        // store padrao da aplicacao (CacheServiceProvider resolve com
        // cache.driver(config('cache.limiter'))), que em producao e "file".
        // FileStore::increment() e read-modify-write sem lock: workers
        // php-fpm concorrentes leem o mesmo contador e gravam o mesmo +1,
        // perdendo incrementos — o atacante em paralelo estoura o teto.
        $this->assertNotNull(
            config('cache.limiter'),
            'config/cache.php precisa definir `limiter`; sem ela o rate limiter herda o store padrao.'
        );

        $this->assertNotSame(
            'file',
            config('cache.limiter'),
            'O rate limiter nao pode usar o store "file": increment() nao e atomico.'
        );
    }

    public function test_rate_limit_conta_de_verdade_no_store_de_producao(): void
    {
        // Exercita o store real de producao (CACHE_LIMITER_STORE=database) em
        // vez do "array" que o phpunit.xml usa. Prova que a tabela `cache`
        // existe, que o store resolve e que contar/bloquear funciona nele —
        // sem isso, um deploy sem a migration derrubaria todo `throttle:`.
        $limiter = new RateLimiter(Cache::driver('database'));

        for ($i = 0; $i < 5; $i++) {
            $this->assertFalse(
                $limiter->tooManyAttempts('chave-de-teste', 5),
                "Bloqueou cedo demais, na tentativa {$i}."
            );
            $limiter->hit('chave-de-teste', 60);
        }

        $this->assertTrue($limiter->tooManyAttempts('chave-de-teste', 5));
        $this->assertSame(0, $limiter->remaining('chave-de-teste', 5));

        // O contador foi parar na tabela de cache, nao no store padrao.
        $this->assertGreaterThan(0, DB::table('cache')->count());
    }
}
