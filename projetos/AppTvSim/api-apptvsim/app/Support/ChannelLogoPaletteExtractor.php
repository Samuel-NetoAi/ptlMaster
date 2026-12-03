<?php

namespace App\Support;

/** Extrai a cor representativa da logo no momento do upload. */
final class ChannelLogoPaletteExtractor
{
    public static function representative(string $path, string $fallback): string
    {
        if (! function_exists('imagecreatefromstring')) {
            return self::normalizeHex($fallback);
        }

        $bytes = @file_get_contents($path);
        $source = $bytes === false ? false : @imagecreatefromstring($bytes);
        if ($source === false) {
            return self::normalizeHex($fallback);
        }

        try {
            $width = imagesx($source);
            $height = imagesy($source);
            if ($width < 1 || $height < 1) {
                return self::normalizeHex($fallback);
            }

            $scale = min(1, 128 / $width, 128 / $height);
            $sampleWidth = max(1, (int) round($width * $scale));
            $sampleHeight = max(1, (int) round($height * $scale));
            $sample = imagecreatetruecolor($sampleWidth, $sampleHeight);
            imagealphablending($sample, false);
            imagesavealpha($sample, true);
            imagecopyresampled(
                $sample,
                $source,
                0,
                0,
                0,
                0,
                $sampleWidth,
                $sampleHeight,
                $width,
                $height,
            );

            try {
                $buckets = [];
                for ($y = 0; $y < $sampleHeight; $y++) {
                    for ($x = 0; $x < $sampleWidth; $x++) {
                        $pixel = imagecolorat($sample, $x, $y);
                        $alpha = ($pixel >> 24) & 0x7F;
                        if ($alpha > 63) {
                            continue;
                        }

                        $red = ($pixel >> 16) & 0xFF;
                        $green = ($pixel >> 8) & 0xFF;
                        $blue = $pixel & 0xFF;
                        [$saturation, $value] = self::saturationAndValue($red, $green, $blue);
                        if ($value < 0.12 ||
                            $saturation < 0.18 ||
                            ($value > 0.96 && $saturation < 0.24)) {
                            continue;
                        }

                        $key = (($red >> 4) << 8) | (($green >> 4) << 4) | ($blue >> 4);
                        $bucket = $buckets[$key] ?? ['red' => 0, 'green' => 0, 'blue' => 0, 'count' => 0, 'score' => 0.0];
                        $bucket['red'] += $red;
                        $bucket['green'] += $green;
                        $bucket['blue'] += $blue;
                        $bucket['count']++;
                        $bucket['score'] += 0.55 + ($saturation * 0.45);
                        $buckets[$key] = $bucket;
                    }
                }

                if ($buckets === []) {
                    return self::normalizeHex($fallback);
                }

                usort($buckets, fn (array $a, array $b) => $b['score'] <=> $a['score']);
                $selected = $buckets[0];

                return sprintf(
                    '#%02X%02X%02X',
                    (int) round($selected['red'] / $selected['count']),
                    (int) round($selected['green'] / $selected['count']),
                    (int) round($selected['blue'] / $selected['count']),
                );
            } finally {
                imagedestroy($sample);
            }
        } finally {
            imagedestroy($source);
        }
    }

    private static function saturationAndValue(int $red, int $green, int $blue): array
    {
        $maximum = max($red, $green, $blue) / 255;
        $minimum = min($red, $green, $blue) / 255;
        $saturation = $maximum <= 0.0 ? 0.0 : ($maximum - $minimum) / $maximum;

        return [$saturation, $maximum];
    }

    private static function normalizeHex(string $hex): string
    {
        $hex = strtoupper($hex);

        return preg_match('/^#[0-9A-F]{6}$/', $hex) === 1 ? $hex : '#17C984';
    }
}
