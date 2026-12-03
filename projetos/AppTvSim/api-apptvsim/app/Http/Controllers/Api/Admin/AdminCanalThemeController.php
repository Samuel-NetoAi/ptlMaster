<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\Canal;
use App\Models\CanalThemeVersion;
use App\Models\User;
use App\Support\ChannelThemeTemplate;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class AdminCanalThemeController extends Controller
{
    public function show(Request $request, string $canalUuid): JsonResponse
    {
        $canal = $this->resolveCanal($canalUuid, $request->user());
        if ($canal instanceof JsonResponse) {
            return $canal;
        }

        $draft = $canal->themeVersions()->where('status', 'draft')->latest('version')->first();
        $published = $canal->themeVersions()->where('status', 'published')->latest('version')->first();

        return response()->json([
            'data' => [
                'canal' => $this->formatCanal($canal),
                'template' => ChannelThemeTemplate::forCanal($canal),
                'draft' => $draft === null ? null : $this->formatTheme($draft),
                'published' => $published === null ? null : $this->formatTheme($published),
            ],
        ]);
    }

    /** Cria ou reinicia o rascunho a partir do esqueleto da TV Sim Brasil. */
    public function createTemplateDraft(Request $request, string $canalUuid): JsonResponse
    {
        $canal = $this->resolveCanal($canalUuid, $request->user());
        if ($canal instanceof JsonResponse) {
            return $canal;
        }

        $theme = DB::transaction(function () use ($canal, $request): CanalThemeVersion {
            $lockedCanal = Canal::query()->lockForUpdate()->findOrFail($canal->id);
            $template = ChannelThemeTemplate::forCanal($lockedCanal);
            $draft = $lockedCanal->themeVersions()->where('status', 'draft')->lockForUpdate()->latest('version')->first();

            if ($draft === null) {
                $draft = new CanalThemeVersion([
                    'version' => ((int) $lockedCanal->themeVersions()->max('version')) + 1,
                    'status' => 'draft',
                    'created_by' => $request->user()->id,
                ]);
                $draft->canal()->associate($lockedCanal);
            }

            $draft->fill($this->themeAttributes($template));
            $draft->save();

            return $draft->refresh();
        });

        return response()->json(['data' => $this->formatTheme($theme)]);
    }

    /** Salva paleta gerada na etapa 6 ou ajustes manuais feitos na prévia. */
    public function saveDraft(Request $request, string $canalUuid): JsonResponse
    {
        $canal = $this->resolveCanal($canalUuid, $request->user());
        if ($canal instanceof JsonResponse) {
            return $canal;
        }

        $payload = $request->validate([
            'version' => ['nullable', 'integer', 'min:1'],
            'source' => ['required', 'in:template,generated,manual'],
            'representative_color' => ['nullable', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'tokens' => ['required', 'array'],
            'tokens.primary' => ['required', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'tokens.secondary' => ['required', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'tokens.background' => ['required', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'tokens.surface' => ['required', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'tokens.text_primary' => ['required', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'tokens.text_secondary' => ['required', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'tokens.border' => ['required', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'tokens.on_primary' => ['required', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'tokens.indicator' => ['required', 'regex:/^#[0-9A-Fa-f]{6}$/'],
            'layout' => ['required', 'array'],
            'layout.template' => ['required', 'in:tv-sim-brasil'],
            'layout.schema_version' => ['required', 'integer', 'min:1'],
            'layout.home_order' => ['required', 'array'],
            'layout.home_order.*' => ['required', 'distinct', 'in:hero,exclusives,topTen,continueWatching'],
        ]);

        $this->assertSafeContrast($payload['tokens']);

        $result = DB::transaction(function () use ($canal, $payload, $request): CanalThemeVersion|JsonResponse {
            $lockedCanal = Canal::query()->lockForUpdate()->findOrFail($canal->id);
            $draft = $lockedCanal->themeVersions()->where('status', 'draft')->lockForUpdate()->latest('version')->first();

            if ($draft !== null && isset($payload['version']) && $draft->version !== $payload['version']) {
                return $this->versionConflict($draft->version);
            }

            if ($draft === null && isset($payload['version'])) {
                return $this->versionConflict(null);
            }

            if ($draft === null) {
                $draft = new CanalThemeVersion([
                    'version' => ((int) $lockedCanal->themeVersions()->max('version')) + 1,
                    'status' => 'draft',
                    'created_by' => $request->user()->id,
                ]);
                $draft->canal()->associate($lockedCanal);
            }

            $draft->fill($this->themeAttributes($payload));
            $draft->save();

            return $draft->refresh();
        });

        if ($result instanceof JsonResponse) {
            return $result;
        }

        return response()->json(['data' => $this->formatTheme($result)]);
    }

    public function publish(Request $request, string $canalUuid): JsonResponse
    {
        $canal = $this->resolveCanal($canalUuid, $request->user());
        if ($canal instanceof JsonResponse) {
            return $canal;
        }

        $payload = $request->validate(['version' => ['required', 'integer', 'min:1']]);

        $result = DB::transaction(function () use ($canal, $payload, $request): CanalThemeVersion|JsonResponse {
            $lockedCanal = Canal::query()->lockForUpdate()->findOrFail($canal->id);
            $draft = $lockedCanal->themeVersions()->where('status', 'draft')->lockForUpdate()->latest('version')->first();

            if ($draft === null || $draft->version !== $payload['version']) {
                return $this->versionConflict($draft?->version);
            }

            $lockedCanal->themeVersions()
                ->where('status', 'published')
                ->update(['status' => 'archived']);

            $draft->update([
                'status' => 'published',
                'published_by' => $request->user()->id,
                'published_at' => now(),
            ]);

            // Mantém clientes antigos alinhados à cor principal publicada.
            $lockedCanal->update(['color' => $draft->primary]);

            return $draft->refresh();
        });

        if ($result instanceof JsonResponse) {
            return $result;
        }

        return response()->json(['data' => $this->formatTheme($result)]);
    }

    private function resolveCanal(string $uuid, User $user): Canal|JsonResponse
    {
        $canal = Canal::query()->where('uuid', $uuid)->first();

        if ($canal === null) {
            return response()->json([
                'error' => ['code' => 'CANAL_NOT_FOUND', 'message' => 'Canal não encontrado.', 'details' => null],
            ], 404);
        }

        if (! $user->isSuperAdmin() && ! $canal->admins()->where('users.id', $user->id)->exists()) {
            return response()->json([
                'error' => ['code' => 'FORBIDDEN', 'message' => 'Você não tem acesso a este canal.', 'details' => null],
            ], 403);
        }

        return $canal;
    }

    private function themeAttributes(array $payload): array
    {
        $attributes = [
            'source' => $payload['source'],
            'representative_color' => isset($payload['representative_color'])
                ? strtoupper($payload['representative_color'])
                : null,
            'layout' => $payload['layout'],
        ];

        foreach (CanalThemeVersion::TOKEN_FIELDS as $field) {
            $attributes[$field] = strtoupper($payload['tokens'][$field]);
        }

        return $attributes;
    }

    private function assertSafeContrast(array $tokens): void
    {
        $checks = [
            ['tokens.primary', $tokens['primary'], $tokens['background'], 3.0, 'A cor principal precisa ter contraste mínimo de 3:1 com o fundo.'],
            ['tokens.text_primary', $tokens['text_primary'], $tokens['background'], 4.5, 'O texto principal precisa ter contraste mínimo de 4,5:1 com o fundo.'],
            ['tokens.text_secondary', $tokens['text_secondary'], $tokens['background'], 3.0, 'O texto secundário precisa ter contraste mínimo de 3:1 com o fundo.'],
            ['tokens.on_primary', $tokens['on_primary'], $tokens['primary'], 4.5, 'O texto sobre a cor principal precisa ter contraste mínimo de 4,5:1.'],
        ];

        $errors = [];
        foreach ($checks as [$field, $foreground, $background, $minimum, $message]) {
            if (ChannelThemeTemplate::contrastRatio($foreground, $background) < $minimum) {
                $errors[$field] = [$message];
            }
        }

        if ($errors !== []) {
            throw ValidationException::withMessages($errors);
        }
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
        ];
    }

    private function formatTheme(CanalThemeVersion $theme): array
    {
        return $theme->toThemeApiArray();
    }

    private function versionConflict(?int $currentVersion): JsonResponse
    {
        return response()->json([
            'error' => [
                'code' => 'THEME_VERSION_CONFLICT',
                'message' => 'O rascunho mudou. Recarregue a prévia antes de continuar.',
                'details' => ['current_version' => $currentVersion],
            ],
        ], 409);
    }
}
