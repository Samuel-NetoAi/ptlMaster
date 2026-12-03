<?php

namespace App\Support;

use Illuminate\Support\Facades\Storage;

/**
 * Campos de imagem (thumbnail_url, banner_url, logo_url, avatar_url etc.)
 * guardam um destes três formatos: null, "asset:..." (asset embutido no
 * Flutter, sem HTTP — ver ContentFactory/AdminCanalController),
 * ou o path relativo dentro do disco "public" (ex.: "images/content/uuid/x.png").
 * Nunca gravar URL absoluta: ela prende o host (APP_URL) do momento do
 * upload, e quebra se a máquina trocar de rede/IP depois — resolver a URL
 * em tempo de leitura evita isso. Ver incidente 2026-08-10.
 */
class PublicStorageUrl
{
    public static function resolve(?string $value): ?string
    {
        if ($value === null || $value === '' || self::isPassthrough($value)) {
            return $value;
        }

        return Storage::disk('public')->url($value);
    }

    /**
     * Path relativo real gravado no disco "public" (não null, não preset
     * "asset:...", não URL externa/legada) — o único caso em que faz
     * sentido apagar o arquivo antigo do disco ao substituir por um novo.
     */
    public static function isManagedFile(?string $rawValue): bool
    {
        return $rawValue !== null && $rawValue !== '' && ! self::isPassthrough($rawValue);
    }

    private static function isPassthrough(string $value): bool
    {
        return str_starts_with($value, 'asset:')
            || str_starts_with($value, 'http://')
            || str_starts_with($value, 'https://');
    }
}
