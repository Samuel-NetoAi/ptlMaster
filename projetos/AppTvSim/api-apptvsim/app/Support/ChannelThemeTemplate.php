<?php

namespace App\Support;

use App\Models\Canal;

/**
 * Configuração estrutural inicial de todo tenant. A identidade muda; o
 * esqueleto e a ordem-base continuam sendo os da TV Sim Brasil.
 */
final class ChannelThemeTemplate
{
    public static function forCanal(Canal $canal): array
    {
        return self::fromRepresentativeColor($canal->color, 'template');
    }

    public static function fromRepresentativeColor(
        string $representativeColor,
        string $source = 'generated',
    ): array {
        $background = '#090B0A';
        $representative = self::normalizeHex($representativeColor);
        $primary = self::ensureContrast($representative, $background, 3.0);

        return [
            'source' => $source,
            'representative_color' => $representative,
            'tokens' => [
                'primary' => $primary,
                'secondary' => self::blend($primary, '#FFFFFF', 0.20),
                'background' => $background,
                'surface' => '#101713',
                'text_primary' => '#FFFFFF',
                'text_secondary' => '#A8B0AC',
                'border' => '#2A332F',
                'on_primary' => self::bestForeground($primary),
                'indicator' => $primary,
            ],
            'layout' => [
                'template' => 'tv-sim-brasil',
                'schema_version' => 1,
                'home_order' => ['hero', 'exclusives', 'topTen', 'continueWatching'],
            ],
        ];
    }

    public static function contrastRatio(string $foreground, string $background): float
    {
        $a = self::luminance($foreground);
        $b = self::luminance($background);

        return (max($a, $b) + 0.05) / (min($a, $b) + 0.05);
    }

    private static function ensureContrast(string $color, string $background, float $minimum): string
    {
        $candidate = $color;
        $target = self::luminance($background) < 0.5 ? '#FFFFFF' : '#000000';

        for ($step = 1; $step <= 10 && self::contrastRatio($candidate, $background) < $minimum; $step++) {
            $candidate = self::blend($color, $target, $step / 10);
        }

        return $candidate;
    }

    public static function bestForeground(string $background): string
    {
        return self::contrastRatio('#000000', $background) >= self::contrastRatio('#FFFFFF', $background)
            ? '#000000'
            : '#FFFFFF';
    }

    private static function normalizeHex(?string $hex): string
    {
        $hex = strtoupper((string) $hex);

        return preg_match('/^#[0-9A-F]{6}$/', $hex) === 1 ? $hex : '#17C984';
    }

    private static function blend(string $from, string $to, float $amount): string
    {
        [$fr, $fg, $fb] = self::rgb($from);
        [$tr, $tg, $tb] = self::rgb($to);

        return sprintf(
            '#%02X%02X%02X',
            (int) round($fr + (($tr - $fr) * $amount)),
            (int) round($fg + (($tg - $fg) * $amount)),
            (int) round($fb + (($tb - $fb) * $amount)),
        );
    }

    private static function luminance(string $hex): float
    {
        $channels = array_map(function (int $value): float {
            $channel = $value / 255;

            return $channel <= 0.03928
                ? $channel / 12.92
                : (($channel + 0.055) / 1.055) ** 2.4;
        }, self::rgb($hex));

        return (0.2126 * $channels[0]) + (0.7152 * $channels[1]) + (0.0722 * $channels[2]);
    }

    private static function rgb(string $hex): array
    {
        $hex = ltrim(self::normalizeHex($hex), '#');

        return [hexdec(substr($hex, 0, 2)), hexdec(substr($hex, 2, 2)), hexdec(substr($hex, 4, 2))];
    }
}
