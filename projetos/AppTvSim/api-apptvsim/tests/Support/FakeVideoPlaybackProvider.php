<?php

namespace Tests\Support;

use App\Contracts\Video\VideoInfo;
use App\Contracts\Video\VideoPlaybackProvider;
use App\Services\PlayerTvSim\PlayerTvSimException;

final class FakeVideoPlaybackProvider implements VideoPlaybackProvider
{
    /** @var array<string, float|null> */
    public array $durations = [];

    public bool $failMetadataLookup = false;

    public int $metadataCalls = 0;

    public function resolvePlaybackUrl(?string $videoRef, string $contentType, string $quality = 'auto'): string
    {
        return 'https://video.test/playback.m3u8';
    }

    public function resolvePreviewUrl(?string $videoRef, string $contentType): ?string
    {
        return 'https://video.test/preview.m3u8';
    }

    public function getVideoInfo(?string $videoRef): ?VideoInfo
    {
        $this->metadataCalls++;

        if ($this->failMetadataLookup) {
            throw new PlayerTvSimException('Provider indisponível no teste.');
        }

        if ($videoRef === null || ! array_key_exists($videoRef, $this->durations)) {
            return null;
        }

        return new VideoInfo(
            width: 1920,
            height: 1080,
            durationSeconds: $this->durations[$videoRef],
            status: 'ready',
        );
    }
}
