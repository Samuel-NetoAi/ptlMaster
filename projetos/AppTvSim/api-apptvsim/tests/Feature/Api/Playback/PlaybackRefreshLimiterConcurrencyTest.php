<?php

namespace Tests\Feature\Api\Playback;

use App\Services\Video\PlaybackRefreshLimiter;
use Illuminate\Http\Exceptions\ThrottleRequestsException;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\File;
use Tests\TestCase;

/**
 * Admissão concorrente real (processos separados) no driver `file`, cujo
 * increment() lê e depois grava: sem o lock de admissão, incrementos se
 * perdem e mais requisições passam do teto do que deveriam.
 */
class PlaybackRefreshLimiterConcurrencyTest extends TestCase
{
    private const PROCESSES = 8;

    private string $path;

    protected function setUp(): void
    {
        parent::setUp();
        if (! function_exists('pcntl_fork') || ! function_exists('posix_kill')) {
            $this->markTestSkipped('pcntl/posix indisponíveis.');
        }
        $this->path = sys_get_temp_dir().'/tvsim-limiter-'.bin2hex(random_bytes(6));
        File::ensureDirectoryExists($this->path);
    }

    protected function tearDown(): void
    {
        File::deleteDirectory($this->path);
        parent::tearDown();
    }

    private function store()
    {
        return Cache::build(['driver' => 'file', 'path' => $this->path]);
    }

    /** Dispara N processos que tentam admitir ao mesmo tempo; devolve quantos foram aceitos. */
    private function race(int $max): int
    {
        $children = [];
        $start = microtime(true) + 0.3; // largada comum
        for ($i = 0; $i < self::PROCESSES; $i++) {
            $pid = pcntl_fork();
            if ($pid === 0) {
                time_sleep_until($start);
                $ok = true;
                try {
                    (new PlaybackRefreshLimiter($this->store(), maxAttempts: $max))->admit(7, 'video-x');
                } catch (ThrottleRequestsException) {
                    $ok = false;
                }
                // Sai sem rodar shutdown do PHPUnit/Laravel no processo filho.
                file_put_contents($this->path.'/result-'.getmypid(), $ok ? '1' : '0');
                posix_kill(getmypid(), SIGKILL);
            }
            $children[] = $pid;
        }
        foreach ($children as $pid) {
            pcntl_waitpid($pid, $status);
        }

        $accepted = 0;
        foreach (glob($this->path.'/result-*') as $file) {
            $accepted += (int) file_get_contents($file);
        }

        return $accepted;
    }

    public function test_contagem_concorrente_nao_perde_incrementos(): void
    {
        $this->assertSame(self::PROCESSES, $this->race(max: 100));
        $this->assertSame(self::PROCESSES, (new PlaybackRefreshLimiter($this->store()))->attempts(7, 'video-x'));
    }

    public function test_requisicoes_simultaneas_nao_passam_do_teto(): void
    {
        $this->assertSame(3, $this->race(max: 3));
    }
}
