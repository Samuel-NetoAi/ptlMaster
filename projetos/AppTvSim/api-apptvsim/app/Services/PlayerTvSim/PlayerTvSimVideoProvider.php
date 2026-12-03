<?php

namespace App\Services\PlayerTvSim;

use App\Contracts\Video\PlaybackSource;
use App\Contracts\Video\ResolvesPlaybackSource;
use App\Contracts\Video\VideoInfo;
use App\Contracts\Video\VideoLibraryItem;
use App\Contracts\Video\VideoLibraryProvider;
use App\Contracts\Video\VideoPlaybackProvider;
use App\Services\Video\PlaybackUnavailableException;
use Carbon\CarbonImmutable;
use GuzzleHttp\Psr7\Uri;
use GuzzleHttp\Psr7\UriResolver;
use Illuminate\Contracts\Cache\Lock;
use Illuminate\Contracts\Cache\LockTimeoutException;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Throwable;

/**
 * Adapta o TV Sim Player (player.tvsimbrasil.com.br) a VideoPlaybackProvider
 * e VideoLibraryProvider.
 *
 * Ainda não implementa `VideoUploadProvider`. A API documenta upload multipart,
 * mas a automação de renditions precisa ser autorizada e implementada antes de
 * uso em produção.
 *
 * O Player TV Sim não expõe a chave de assinatura: toda URL privada exige uma
 * chamada HTTP saindo do Laravel. Por isso resolvePlaybackUrl() é
 * cache-first (ver §3.1 e §4 da spec): sem cache, cada resposta de
 * catálogo/feed dependeria da latência/disponibilidade do servidor de
 * vídeo, no caminho crítico de toda tela do app.
 */
class PlayerTvSimVideoProvider implements ResolvesPlaybackSource, VideoLibraryProvider, VideoPlaybackProvider
{
    /**
     * v2 guarda URL + validade efetiva juntas. A chave antiga
     * (`player_tvsim:playback_url:*`, só a string) não é lida: num downgrade o
     * código antigo apenas não acha a dele e emite token novo.
     */
    private const PLAYBACK_CACHE_PREFIX = 'player_tvsim:playback:v2:';

    /**
     * Duração do lock de emissão: maior que o pior caso da chamada ao Player
     * (3 tentativas × MINT_TIMEOUT_SECONDS + backoff ≈ 25 s).
     */
    private const MINT_LOCK_SECONDS = 40;

    /** Quanto uma requisição espera outra emissão do mesmo vídeo terminar. */
    private const MINT_LOCK_WAIT_SECONDS = 10;

    /** Mapa de status bruto do TV Sim Player para os 4 baldes fixos de VideoLibraryItem. */
    private const STATUS_MAP = [
        'queued' => 'queued',
        'processing' => 'processing',
        'ready' => 'ready',
        'error' => 'error',
    ];

    public function __construct(
        private readonly PlayerTvSimClient $client,
    ) {}

    public function resolvePlaybackUrl(?string $videoRef, string $contentType, string $quality = 'auto'): string
    {
        return $this->resolvePlaybackSource($videoRef, $contentType, $quality)->url;
    }

    public function resolvePlaybackSource(
        ?string $videoRef,
        string $contentType,
        string $quality = 'auto',
        bool $forceRefresh = false,
    ): PlaybackSource {
        if ($videoRef === null || trim($videoRef) === '') {
            // Demonstração exige ambiente restrito, opt-in e URL explícita.
            // Validade desconhecida: quem chama decide o que informar.
            return new PlaybackSource($this->fallbackUrl($quality), null);
        }

        $entry = $forceRefresh
            ? $this->forceRefreshedEntry($videoRef)
            : $this->signedPlaybackEntry($videoRef);
        if ($entry === null) {
            // Falha de vídeo real nunca deve tocar outro vídeo no lugar.
            throw new PlaybackUnavailableException;
        }

        // As variantes herdam a query (token) da master, logo a mesma validade.
        return new PlaybackSource(
            $this->selectQuality($entry['url'], $quality),
            CarbonImmutable::createFromTimestamp($entry['expires_at']),
        );
    }

    /** Mantém ABR no automático; escolhas explícitas usam as versões do manifesto. */
    private function selectQuality(string $master, string $quality): string
    {
        if (! preg_match('/^(360|480|720|1080)p$/', $quality, $match)) {
            return $master;
        }

        try {
            $variants = Cache::remember('player_tvsim:variants:'.hash('sha256', $master), 300, function () use ($master): array {
                $response = Http::withOptions(['verify' => config('player_tvsim.verify_ssl', true)])
                    ->timeout(8)->get($master)->throw();
                $variants = [];
                $height = null;
                foreach (preg_split('/\r?\n/', $response->body()) as $line) {
                    $line = trim($line);
                    if (str_starts_with($line, '#EXT-X-STREAM-INF:')) {
                        // "1080p" refere-se ao lado menor: vídeo vertical 1080x1920 também é 1080p.
                        $height = preg_match('/RESOLUTION=(\d+)x(\d+)/', $line, $resolution)
                            ? min((int) $resolution[1], (int) $resolution[2]) : null;
                    } elseif ($line !== '' && ! str_starts_with($line, '#')) {
                        if ($height !== null) {
                            $base = new Uri($master);
                            $uri = UriResolver::resolve($base, new Uri($line));
                            // Assinaturas relativas do Player precisam acompanhar a playlist.
                            if ($uri->getHost() === $base->getHost() && $uri->getQuery() === '') {
                                $uri = $uri->withQuery($base->getQuery());
                            }
                            $variants[$height] = (string) $uri;
                        }
                        $height = null;
                    }
                }
                ksort($variants, SORT_NUMERIC);

                return $variants;
            });
            $selected = null;
            foreach ($variants as $height => $url) {
                if ($height <= (int) $match[1]) {
                    $selected = $url;
                }
            }

            return $selected ?? (reset($variants) ?: $master);
        } catch (Throwable) {
            // Uma falha na consulta das qualidades não impede assistir pelo ABR.
            return $master;
        }
    }

    /**
     * Preview de feed/catálogo. Diferente do LegacyStreamVideoProvider (que devolve
     * URL sem assinatura), este provider reaproveita a mesma URL assinada
     * cacheada de resolvePlaybackUrl(): vídeo real nasce `private` por
     * padrão neste adapter (config('player_tvsim.default_visibility')), e
     * uma URL sem token bate em 403 para conteúdo privado — ver §3.6 da spec.
     */
    public function resolvePreviewUrl(?string $videoRef, string $contentType): ?string
    {
        if ($videoRef === null || $videoRef === '') {
            return null;
        }

        return $this->signedPlaybackEntry($videoRef)['url'] ?? null;
    }

    public function getVideoInfo(?string $videoRef): ?VideoInfo
    {
        if ($videoRef === null || $videoRef === '') {
            return null;
        }

        $raw = $this->client->getVideo($videoRef);

        return new VideoInfo(
            width: isset($raw['width']) ? (int) $raw['width'] : null,
            height: isset($raw['height']) ? (int) $raw['height'] : null,
            durationSeconds: isset($raw['duration']) ? (float) $raw['duration'] : null,
            status: isset($raw['status']) ? (string) $raw['status'] : null,
        );
    }

    /**
     * URL assinada + validade efetiva, servida do cache sempre que possível
     * (ver docblock da classe). Retorna null se a chamada ao provider falhar —
     * quem chama decide o fallback, nunca deixa a exceção propagar para uma
     * resposta de catálogo/feed inteira por causa de um único vídeo
     * indisponível.
     *
     * @return array{url: string, expires_at: int, minted_at: int, stored_at?: float}|null
     */
    private function signedPlaybackEntry(string $videoRef): ?array
    {
        $cached = Cache::get(self::PLAYBACK_CACHE_PREFIX.$videoRef);
        if ($this->isUsableEntry($cached)) {
            return $cached;
        }

        // Cache ausente/vencido: emite sob o mesmo lock da renovação forçada,
        // relendo o cache depois de adquiri-lo (quem esperou reaproveita a
        // emissão de quem estava na frente, em vez de emitir de novo).
        try {
            return $this->mintLock($videoRef)->block(self::MINT_LOCK_WAIT_SECONDS, function () use ($videoRef): ?array {
                $current = Cache::get(self::PLAYBACK_CACHE_PREFIX.$videoRef);
                if ($this->isUsableEntry($current)) {
                    return $current;
                }

                return $this->tryMintAndStore($videoRef);
            });
        } catch (LockTimeoutException) {
            Log::warning('Emissão de URL de reprodução ainda em andamento; desistindo desta requisição.', [
                'video_ref' => $videoRef,
            ]);

            return null;
        }
    }

    /**
     * Lock por vídeo compartilhado pela emissão normal e pela renovação
     * forçada. Dura mais que o orçamento de rede da emissão
     * (PlayerTvSimClient::MINT_*), para não expirar no meio dela.
     */
    private function mintLock(string $videoRef): Lock
    {
        return Cache::lock(self::PLAYBACK_CACHE_PREFIX.'lock:'.$videoRef, self::MINT_LOCK_SECONDS);
    }

    /** @return array{url: string, expires_at: int, minted_at: int, stored_at?: float}|null */
    private function tryMintAndStore(string $videoRef): ?array
    {
        try {
            return $this->mintAndStore($videoRef);
        } catch (PlayerTvSimException $e) {
            $this->logMintFailure($videoRef, $e);

            return null;
        }
    }

    /**
     * Renovação forçada (cliente recebeu URL expirada). Uma emissão por vídeo
     * de cada vez (lock); reaproveita só uma emissão concluída DEPOIS que este
     * pedido chegou (feita por outra renovação enquanto ele esperava o lock).
     * Sem janela de tempo. O cache antigo só é substituído depois que a nova
     * URL for emitida com sucesso.
     *
     * @return array{url: string, expires_at: int, minted_at: int, stored_at?: float}|null
     */
    private function forceRefreshedEntry(string $videoRef): ?array
    {
        // Singleflight preciso, sem janela de tempo: só reaproveita uma emissão
        // GRAVADA DEPOIS que este pedido chegou (ou seja, feita por outra renovação
        // enquanto este esperava o lock). Uma emissão anterior pode ser justamente a
        // URL que o cliente acabou de ver falhar (ex.: Player reiniciado).
        $requestedAt = $this->preciseNow();
        try {
            return $this->mintLock($videoRef)->block(self::MINT_LOCK_WAIT_SECONDS, function () use ($videoRef, $requestedAt): ?array {
                $current = Cache::get(self::PLAYBACK_CACHE_PREFIX.$videoRef);
                if ($this->isUsableEntry($current) && ($current['stored_at'] ?? 0) >= $requestedAt) {
                    return $current;
                }

                return $this->tryMintAndStore($videoRef);
            });
        } catch (LockTimeoutException) {
            // Outra renovação do mesmo vídeo ainda em voo: não devolve a URL
            // antiga como se fosse renovada; o cliente tenta de novo depois.
            throw new PlaybackUnavailableException;
        }
    }

    /** @return array{url: string, expires_at: int, minted_at: int, stored_at?: float} */
    private function mintAndStore(string $videoRef): array
    {
        $ttl = (int) config('player_tvsim.playback_token_ttl_seconds');
        $margin = (int) config('player_tvsim.playback_token_refresh_margin_seconds');
        // Instante anterior à chamada: a validade calculada nunca passa da real.
        $mintedAt = CarbonImmutable::now()->getTimestamp();

        $result = $this->client->mintPlaybackToken($videoRef, $ttl);
        $url = $result['urls']['hls'] ?? null;
        if (! is_string($url) || $url === '') {
            throw new PlayerTvSimException(
                "TV Sim Player não retornou uma URL de HLS ao gerar o token do vídeo {$videoRef}."
            );
        }

        $expiresAt = $mintedAt + $ttl;
        $reported = $this->reportedExpiry($result['expiresAt'] ?? null, $mintedAt, $ttl);
        if ($reported !== null && $reported < $expiresAt) {
            $expiresAt = $reported;
        }

        // stored_at: quando a emissão terminou (base do singleflight da renovação).
        $entry = ['url' => $url, 'expires_at' => $expiresAt, 'minted_at' => $mintedAt, 'stored_at' => $this->preciseNow()];

        // O cache nunca sobrevive à validade útil (validade - margem).
        $cacheSeconds = $expiresAt - $margin - CarbonImmutable::now()->getTimestamp();
        if ($cacheSeconds > 0) {
            Cache::put(self::PLAYBACK_CACHE_PREFIX.$videoRef, $entry, $cacheSeconds);
        }

        return $entry;
    }

    /**
     * `expiresAt` do Player tem semântica ainda não confirmada (segundos ou
     * milissegundos Unix). Só é usado para ENCURTAR a validade calculada, e
     * só quando plausível; caso contrário é ignorado.
     */
    private function reportedExpiry(mixed $raw, int $mintedAt, int $ttl): ?int
    {
        if (! is_int($raw) && ! (is_string($raw) && ctype_digit($raw))) {
            return null;
        }
        $value = (int) $raw;
        if ($value > 100_000_000_000) {
            $value = intdiv($value, 1000);
        }

        return $value > $mintedAt && $value <= $mintedAt + $ttl + 60 ? $value : null;
    }

    /** Segundos Unix com fração; respeita o relógio de teste (Carbon). */
    private function preciseNow(): float
    {
        return (float) CarbonImmutable::now()->format('U.u');
    }

    private function isUsableEntry(mixed $entry): bool
    {
        $margin = (int) config('player_tvsim.playback_token_refresh_margin_seconds');

        return is_array($entry)
            && is_string($entry['url'] ?? null) && $entry['url'] !== ''
            && is_int($entry['expires_at'] ?? null)
            && is_int($entry['minted_at'] ?? null)
            && CarbonImmutable::now()->getTimestamp() < $entry['expires_at'] - $margin;
    }

    private function logMintFailure(string $videoRef, PlayerTvSimException $e): void
    {
        Log::warning('TV Sim Player indisponível ao resolver URL de reprodução.', [
            'video_ref' => $videoRef,
            'exception_type' => $e::class,
        ]);
    }

    public function listVideos(?string $query, int $limit, int $offset): array
    {
        $result = $this->client->listVideos($query, $limit, $offset);

        return [
            'items' => array_map($this->toLibraryItem(...), $result['items']),
            'total' => $result['total'],
        ];
    }

    /** @param array<string, mixed> $raw */
    private function toLibraryItem(array $raw): VideoLibraryItem
    {
        $rawStatus = isset($raw['status']) ? (string) $raw['status'] : null;

        return new VideoLibraryItem(
            id: (string) ($raw['id'] ?? ''),
            title: (string) ($raw['title'] ?? ''),
            status: self::STATUS_MAP[$rawStatus] ?? 'error',
            durationSeconds: isset($raw['duration']) ? (float) $raw['duration'] : null,
            width: isset($raw['width']) ? (int) $raw['width'] : null,
            height: isset($raw['height']) ? (int) $raw['height'] : null,
            posterUrl: isset($raw['urls']['poster']) ? (string) $raw['urls']['poster'] : null,
            createdAt: isset($raw['created_at']) ? (string) $raw['created_at'] : null,
        );
    }

    private function fallbackUrl(string $quality): string
    {
        if (! app()->environment(['local', 'testing']) || ! config('playback.allow_demo_fallback', false)) {
            throw new PlaybackUnavailableException;
        }
        $fallback = config("playback.fallback_urls.$quality") ?: config('playback.fallback_urls.auto');
        if (! is_string($fallback) || trim($fallback) === '') {
            throw new PlaybackUnavailableException;
        }

        return $fallback;
    }
}
