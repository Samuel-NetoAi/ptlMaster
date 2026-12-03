<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // #12 da auditoria: nada no banco impedia dois convites pendentes
        // duplicados pro mesmo e-mail (só limpeza no app, em AdminUserController::
        // invite(), que tem uma janela de corrida). Um unique(email) simples
        // quebraria o histórico — precisamos manter várias linhas por e-mail ao
        // longo do tempo (convite aceito, revogado, reconvidado etc., exibido em
        // invitations()). Solução: coluna virtual que só carrega o e-mail
        // enquanto o convite está pendente (accepted_at null); convites aceitos
        // "somem" da coluna (viram null) e não colidem no unique.

        // Limpa duplicados pendentes pré-existentes antes do unique — mantém
        // só o convite pendente mais recente por e-mail.
        $duplicateEmails = DB::table('admin_invitations')
            ->whereNull('accepted_at')
            ->select('email')
            ->groupBy('email')
            ->havingRaw('count(*) > 1')
            ->pluck('email');

        foreach ($duplicateEmails as $email) {
            $idsToKeep = DB::table('admin_invitations')
                ->where('email', $email)
                ->whereNull('accepted_at')
                ->orderByDesc('id')
                ->limit(1)
                ->pluck('id');

            DB::table('admin_invitations')
                ->where('email', $email)
                ->whereNull('accepted_at')
                ->whereNotIn('id', $idsToKeep)
                ->delete();
        }

        Schema::table('admin_invitations', function (Blueprint $table) {
            $table->string('pending_email')
                ->virtualAs('CASE WHEN accepted_at IS NULL THEN email ELSE NULL END')
                ->nullable()
                ->after('email');

            $table->unique('pending_email');
        });
    }

    public function down(): void
    {
        Schema::table('admin_invitations', function (Blueprint $table) {
            $table->dropUnique(['pending_email']);
            $table->dropColumn('pending_email');
        });
    }
};
