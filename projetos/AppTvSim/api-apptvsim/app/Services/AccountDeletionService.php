<?php

namespace App\Services;

use App\Models\User;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

/**
 * Exclusão de conta, em um lugar só.
 *
 * Usada tanto pelo DELETE /user/account (app autenticado) quanto pela página
 * pública /conta/excluir. As duas portas de entrada precisam produzir
 * exatamente o mesmo resultado — se divergirem, uma delas vira um caminho que
 * deixa dado pessoal pra trás.
 */
class AccountDeletionService
{
    public function delete(User $user): void
    {
        // Revoga toda sessão, incluindo a que iniciou esta requisição — aqui a
        // conta deixa de existir de verdade, diferente da troca de senha.
        $user->tokens()->delete();
        // Perfis pertencem à conta removida; não reter nomes/fotos pessoais.
        $user->profiles()->delete();
        Storage::disk('public')->deleteDirectory('images/profile-avatars/'.$user->uuid);

        // Só apaga arquivo dentro da pasta do próprio usuário: avatar_url é
        // aceito como string livre em PUT /user/profile (ex.: preset
        // "asset:..."), então confiar nele apagaria o arquivo de outro.
        $ownPrefix = '/storage/images/avatars/'.$user->uuid.'/';
        if (is_string($user->avatar_url) && str_starts_with($user->avatar_url, $ownPrefix)) {
            Storage::disk('public')->deleteDirectory('images/avatars/'.$user->uuid);
        }

        // Anonimiza a conta em vez de apagar a linha: comentários e posts
        // públicos continuam íntegros, sem autoria pessoal. O consumo ligado
        // aos perfis já foi removido acima por cascade. O e-mail original fica
        // livre pra um cadastro novo. .invalid é o TLD reservado (RFC 2606)
        // pra endereço que nunca deve ser entregável.
        // account_deleted_at só marca a conta como removida (não é o soft
        // delete do Eloquent) — a linha continua existindo, então FKs de
        // outras tabelas permanecem íntegras (ver comentário na migration).
        $user->name = 'Usuário removido';
        $user->email = 'removido+'.$user->uuid.'@tvsimbrasil.invalid';
        $user->avatar_url = null;
        $user->password = Hash::make(Str::random(40));
        $user->account_deleted_at = now();
        $user->save();
    }
}
