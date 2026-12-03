<?php

namespace App\Providers;

use App\Contracts\Video\VideoLibraryProvider;
use App\Contracts\Video\VideoPlaybackProvider;
use App\Services\PlayerTvSim\PlayerTvSimVideoProvider;
use Illuminate\Support\ServiceProvider;
use RuntimeException;

class VideoServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        // O match precisa ficar dentro da closure (resolvido só quando o
        // binding é de fato usado), não avaliado direto aqui em register():
        // register() roda em qualquer boot da aplicação, inclusive
        // `composer install`/`package:discover` antes de .env existir — um
        // throw eager aqui quebra isso pra qualquer ambiente novo, não só
        // quando VIDEO_PROVIDER está de fato errado em runtime.
        $this->app->bind(VideoPlaybackProvider::class, fn () => match (config('video.provider')) {
            'player_tvsim' => $this->app->make(PlayerTvSimVideoProvider::class),
            default => throw new RuntimeException(
                "VIDEO_PROVIDER inválido: '".config('video.provider')."'. Valor aceito: player_tvsim."
            ),
        });

        // 'player_tvsim' nunca faz binding de VideoUploadProvider — decisão
        // definitiva do Gustavo (upload é todo do lado dele, ver
        // .specs/video-provider-adapter-player-tvsim.md §3.10), não uma
        // lacuna temporária. VideoLibraryProvider (organização de vídeo no
        // admin) só existe para este provider.
        $this->app->bind(VideoLibraryProvider::class, PlayerTvSimVideoProvider::class);
    }
}
