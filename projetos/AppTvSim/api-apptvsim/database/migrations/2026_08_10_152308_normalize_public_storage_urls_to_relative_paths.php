<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

/**
 * Backfill de dados: thumbnail_url/banner_url/logo_url/header_logo_url
 * gravados como URL absoluta (http://host:porta/storage/...) viram o path
 * relativo dentro do disco "public" (ex.: "images/content/uuid/x.png").
 *
 * Motivo: Storage::disk('public')->url() resolve a URL a partir do APP_URL
 * do momento do upload e essa URL ficava congelada no banco — se o host
 * mudar depois (LAN IP local, domínio), toda capa/logo já enviada quebra
 * silenciosamente mesmo com APP_URL corrigido (2º incidente confirmado,
 * mudanças de endereço da rede local). A partir de agora os models
 * (Content, Episode, Canal) resolvem a URL absoluta em tempo de leitura via
 * App\Support\PublicStorageUrl — o banco só guarda o path relativo.
 *
 * Presets "asset:..." (imagem embutida no Flutter, sem HTTP — ver
 * ContentFactory/CatalogCatalog) e valores nulos são preservados como estão.
 */
return new class extends Migration
{
    private array $columnsByTable = [
        'contents' => ['thumbnail_url', 'banner_url'],
        'episodes' => ['thumbnail_url'],
        'canais' => ['logo_url', 'header_logo_url'],
    ];

    public function up(): void
    {
        foreach ($this->columnsByTable as $table => $columns) {
            foreach ($columns as $column) {
                $this->toRelative($table, $column);
            }
        }
    }

    public function down(): void
    {
        $base = rtrim((string) config('app.url'), '/').'/storage';

        foreach ($this->columnsByTable as $table => $columns) {
            foreach ($columns as $column) {
                $this->toAbsolute($table, $column, $base);
            }
        }
    }

    private function toRelative(string $table, string $column): void
    {
        $rows = DB::table($table)
            ->where(function ($query) use ($column) {
                $query->where($column, 'like', 'http://%')
                    ->orWhere($column, 'like', 'https://%');
            })
            ->get(['id', $column]);

        foreach ($rows as $row) {
            $url = $row->{$column};
            $path = parse_url($url, PHP_URL_PATH) ?? '';
            $prefix = '/storage/';
            $relative = str_starts_with($path, $prefix)
                ? substr($path, strlen($prefix))
                : ltrim($path, '/');

            if ($relative === '') {
                continue;
            }

            DB::table($table)->where('id', $row->id)->update([$column => $relative]);
        }
    }

    private function toAbsolute(string $table, string $column, string $base): void
    {
        $rows = DB::table($table)
            ->whereNotNull($column)
            ->where($column, '!=', '')
            ->where($column, 'not like', 'asset:%')
            ->where($column, 'not like', 'http://%')
            ->where($column, 'not like', 'https://%')
            ->get(['id', $column]);

        foreach ($rows as $row) {
            DB::table($table)->where('id', $row->id)->update([
                $column => $base.'/'.ltrim($row->{$column}, '/'),
            ]);
        }
    }
};
