<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\AccountDeletionService;
use App\Support\AccountProfileContext;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\Rule;
use Illuminate\Validation\Rules\Password;
use Laravel\Sanctum\PersonalAccessToken;

class UserSettingsController extends Controller
{
    public function showProfile(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        return response()->json([
            'data' => $this->formatProfile($user),
        ]);
    }

    public function updateProfile(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $payload = $request->validate([
            'name' => ['sometimes', 'string', 'max:255'],
            'email' => [
                'sometimes',
                'email',
                'max:255',
                Rule::unique('users', 'email')->ignore($user->id),
            ],
            'preferred_language' => ['sometimes', Rule::in(['pt-BR', 'en-US', 'es-ES'])],
            'default_quality' => ['sometimes', Rule::in(['auto', '480p', '720p', '1080p'])],
            'autoplay_enabled' => ['sometimes', 'boolean'],
            'avatar_url' => ['sometimes', 'nullable', 'string', 'max:255'],
        ]);

        $user->fill($payload);
        $user->save();
        $primary = $user->profiles()->where('primary_slot', 1)->first();
        if ($primary) {
            $fields = array_intersect_key($payload, array_flip(['name', 'avatar_url', 'preferred_language', 'default_quality', 'autoplay_enabled']));
            if (isset($fields['name'])) {
                $fields['name'] = mb_substr($fields['name'], 0, 120);
            }
            $primary->update($fields);
        }

        return response()->json([
            'data' => $this->formatProfile($user->fresh()),
        ]);
    }

    public function updatePassword(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $payload = $request->validate([
            'current_password' => ['required', 'current_password'],
            'password' => [
                'required',
                'string',
                'confirmed',
                Password::min(8)->letters()->mixedCase()->numbers()->symbols(),
            ],
        ]);

        $user->password = Hash::make($payload['password']);
        $user->save();

        // Revoga todas as outras sessões — só o token usado nesta própria
        // requisição (já autenticado com a senha atual) sobrevive.
        $currentToken = $user->currentAccessToken();
        $currentTokenId = $currentToken instanceof PersonalAccessToken ? $currentToken->id : null;

        $user->tokens()
            ->when($currentTokenId, fn ($query) => $query->where('id', '!=', $currentTokenId))
            ->delete();

        return response()->json(null, 204);
    }

    public function updateAvatar(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $request->validate([
            // 'image' valida conteúdo real do arquivo (dimensões via getimagesize),
            // não só a extensão — um .php renomeado para .jpg não passa.
            'avatar' => ['required', 'image', 'mimes:jpeg,jpg,png,webp', 'max:5120'],
        ]);

        $directory = "images/avatars/{$user->uuid}";

        // Só apaga o avatar anterior se ele estiver dentro da pasta deste
        // próprio usuário. avatar_url também é aceito como string livre em
        // PUT /user/profile (ex.: preset "asset:..."); se confiássemos nele
        // aqui, um usuário mal-intencionado poderia setar avatar_url apontando
        // para o thumbnail de outro conteúdo (URLs públicas no catálogo) e
        // usar este endpoint para apagá-lo do disco.
        $old = $user->avatar_url;
        $ownPrefix = '/storage/'.$directory.'/';
        if (is_string($old) && str_starts_with($old, $ownPrefix)) {
            Storage::disk('public')->delete(str_replace('/storage/', '', $old));
        }

        // ->store() gera um nome de arquivo aleatório — não usa o nome
        // original enviado pelo cliente, evitando colisão/overwrite ou
        // path traversal via nome de arquivo malicioso.
        $path = $request->file('avatar')->store($directory, 'public');

        $user->avatar_url = Storage::disk('public')->url($path);
        $user->save();
        $user->profiles()->where('primary_slot', 1)->update(['avatar_url' => $user->avatar_url]);

        return response()->json([
            'data' => [
                'avatar_url' => $user->avatar_url,
            ],
        ]);
    }

    public function destroyAccount(Request $request, AccountDeletionService $deletion): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        // Conta 100% social (login via Google/Apple) nunca define senha — a
        // regra current_password nunca passaria contra um hash inexistente,
        // bloqueando pra sempre a exclusão (violaria a App Store Review
        // Guideline 5.1.1(v), que exige poder excluir toda conta criável no
        // app). A sessão Sanctum autenticada já é prova de identidade
        // suficiente nesse caso.
        if ($user->password !== null) {
            $request->validate([
                'current_password' => ['required', 'current_password'],
            ]);
        }

        // O efeito da exclusão (revogar sessões, apagar avatar, anonimizar) vive
        // no service porque a página web /conta/excluir chama o mesmo caminho —
        // duplicar aqui faria uma das duas portas deixar dado pessoal pra trás
        // no dia em que a outra mudasse.
        $deletion->delete($user);

        return response()->json(null, 204);
    }

    /**
     * @return array<string, mixed>
     */
    private function formatProfile(User $user): array
    {
        $profile = app(AccountProfileContext::class)->profile;

        return [
            'id' => $user->uuid,
            'name' => $profile?->name ?? $user->name,
            'email' => $user->email,
            'avatar_url' => $profile ? $profile->avatar_url : $user->avatar_url,
            'subscription_status' => 'inactive',
            'is_admin' => (bool) $user->is_admin,
            'admin_role' => $user->is_admin ? $user->admin_role : null,
            'preferred_language' => $profile?->preferred_language ?? $user->preferred_language,
            'default_quality' => $profile?->default_quality ?? $user->default_quality,
            'autoplay_enabled' => (bool) ($profile?->autoplay_enabled ?? $user->autoplay_enabled),
            'profile_id' => $profile?->uuid,
            'profile_is_primary' => $profile?->primary_slot === 1,
        ];
    }
}
