<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\Canal;
use App\Models\CanalThemeVersion;
use App\Support\ChannelLogoPaletteExtractor;
use App\Support\ChannelThemeTemplate;
use App\Support\PublicStorageUrl;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\Rule;

class AdminCanalController extends Controller
{
    public function store(Request $request): JsonResponse
    {
        $payload = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'slug' => ['required', 'string', 'max:60', 'regex:/^[a-z0-9]+(?:-[a-z0-9]+)*$/', Rule::unique('canais', 'slug')],
            'color' => ['required', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'tagline' => ['nullable', 'string', 'max:160'],
            'visibility' => ['sometimes', 'in:public,private'],
            'display_order' => ['sometimes', 'integer', 'min:0'],
            'is_active' => ['sometimes', 'boolean'],
        ]);

        $canal = Canal::create([
            ...$payload,
            'color' => strtoupper($payload['color']),
            'logo_url' => 'asset:assets/images/app_icon.png',
            'header_logo_url' => null,
            'visibility' => $payload['visibility'] ?? 'public',
            'display_order' => $payload['display_order'] ?? 0,
            'is_active' => $payload['is_active'] ?? true,
        ]);

        return response()->json(['data' => $this->formatCanal($canal)], 201);
    }

    /**
     * "Canais como objetos" — este é o único gatilho que faz um canal
     * aparecer pro usuário final (GET /api/canais público filtra por
     * featured_in_launcher). super_admin apenas: diferente de tema/logo
     * (por canal, `isWritableBy`), isso afeta uma superfície compartilhada
     * por todo mundo — não faz sentido restringir por admin_canal.
     * Exige tema publicado antes de aceitar `true`: evita colocar em
     * destaque um canal sem marca/tema prontos (apareceria com a aparência
     * de fallback da TV Sim Brasil, confuso pro usuário).
     */
    public function updateFeatured(Request $request, string $canalUuid): JsonResponse
    {
        $payload = $request->validate([
            'featured_in_launcher' => ['required', 'boolean'],
        ]);

        $canal = Canal::query()->where('uuid', $canalUuid)->firstOrFail();

        if ($payload['featured_in_launcher'] && $canal->publishedTheme === null) {
            return response()->json([
                'error' => [
                    'code' => 'THEME_REQUIRED',
                    'message' => 'O canal precisa ter um tema publicado antes de entrar em destaque.',
                    'details' => null,
                ],
            ], 422);
        }

        $canal->featured_in_launcher = $payload['featured_in_launcher'];
        $canal->save();

        return response()->json(['data' => $this->formatCanal($canal)]);
    }

    public function uploadLogo(Request $request, string $canalUuid): JsonResponse
    {
        $request->validate([
            // maxWidth/maxHeight travam antes do decode em
            // ChannelLogoPaletteExtractor::representative() — sem isso, um
            // arquivo pequeno mas com dimensões absurdas (ex.: PNG de cor
            // sólida em 20000x20000, poucos KB) decodifica pra ~1,6GB em
            // memória via imagecreatefromstring, estourando o worker.
            'image' => [
                'required',
                'image',
                'mimes:jpeg,jpg,png,webp',
                'max:5120',
                Rule::dimensions()->maxWidth(2000)->maxHeight(2000),
            ],
        ]);

        $canal = Canal::query()->where('uuid', $canalUuid)->firstOrFail();
        if (! $canal->isWritableBy($request->user())) {
            return response()->json([
                'error' => ['code' => 'FORBIDDEN', 'message' => 'Você não tem permissão de escrita neste canal.', 'details' => null],
            ], 403);
        }

        $image = $request->file('image');
        $representative = ChannelLogoPaletteExtractor::representative(
            $image->getRealPath(),
            $canal->color,
        );
        $path = $image->store("images/canais/{$canal->uuid}", 'public');

        try {
            $result = DB::transaction(function () use ($canal, $request, $representative, $path): array {
                $lockedCanal = Canal::query()->lockForUpdate()->findOrFail($canal->id);
                $oldPaths = array_unique(array_filter([
                    $lockedCanal->getRawOriginal('logo_url'),
                    $lockedCanal->getRawOriginal('header_logo_url'),
                ], fn ($value) => PublicStorageUrl::isManagedFile($value)));
                $lockedCanal->update([
                    'logo_url' => $path,
                    'header_logo_url' => $path,
                    'color' => $representative,
                ]);

                $draft = $lockedCanal->themeVersions()->where('status', 'draft')->lockForUpdate()->latest('version')->first();
                if ($draft === null) {
                    $draft = new CanalThemeVersion([
                        'version' => ((int) $lockedCanal->themeVersions()->max('version')) + 1,
                        'status' => 'draft',
                        'created_by' => $request->user()->id,
                    ]);
                    $draft->canal()->associate($lockedCanal);
                }

                $generated = ChannelThemeTemplate::fromRepresentativeColor($representative);
                $draft->fill([
                    'source' => $generated['source'],
                    'representative_color' => $generated['representative_color'],
                    ...$generated['tokens'],
                    'layout' => $generated['layout'],
                ]);
                $draft->save();

                foreach ($oldPaths as $oldPath) {
                    Storage::disk('public')->delete($oldPath);
                }

                return [$lockedCanal->refresh(), $draft->refresh()];
            });
        } catch (\Throwable $exception) {
            Storage::disk('public')->delete($path);
            throw $exception;
        }

        return response()->json([
            'data' => [
                'canal' => $this->formatCanal($result[0]),
                'draft' => $result[1]->toThemeApiArray(),
            ],
        ]);
    }

    private function formatCanal(Canal $canal): array
    {
        return [
            'id' => $canal->uuid,
            'slug' => $canal->slug,
            'name' => $canal->name,
            'logo_url' => $canal->logo_url,
            'header_logo_url' => $canal->header_logo_url,
            'color' => $canal->color,
            'tagline' => $canal->tagline,
            'display_order' => $canal->display_order,
            'is_active' => $canal->is_active,
            'featured_in_launcher' => $canal->featured_in_launcher,
            'theme_version' => $canal->publishedTheme?->version,
        ];
    }
}
