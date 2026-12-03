<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Achado crítico da auditoria de multi-tenancy (2026-08-06,
 * .specs/canais-multi-tenant-painel-inicial.md): `short_comments` nunca
 * ganhou `canal_id`/`BelongsToCanal`, então `toggleLike`/`report`/`destroy`
 * (route-model-binding direto por uuid) não tinham nenhum `CanalScope`
 * protegendo — um usuário no canal B conseguia curtir/denunciar comentário
 * de short do canal A só sabendo o uuid.
 *
 * Mesmo padrão de segurança de `2026_07_27_130000/130001` (coluna nullable +
 * backfill antes do NOT NULL), condensado numa única migration porque aqui é
 * uma tabela isolada corrigida num único deploy coordenado — não o rollout
 * multi-semana das tabelas core original. `canal_id` é denormalizado do
 * `content_id` pai, mesmo padrão já usado por Season/Episode.
 *
 * Backfill por chunk de `contents` (em vez de UPDATE...JOIN) porque
 * `UPDATE ... JOIN` não é portável entre MySQL (produção) e SQLite (suíte de
 * testes) sem grammar dedicada — a suíte roda contra SQLite
 * (RefreshDatabase, ver CanalScopingTest).
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('short_comments', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable()->after('id');
        });

        DB::table('contents')->select('id', 'canal_id')->orderBy('id')->chunk(500, function ($contents) {
            foreach ($contents as $content) {
                DB::table('short_comments')
                    ->where('content_id', $content->id)
                    ->whereNull('canal_id')
                    ->update(['canal_id' => $content->canal_id]);
            }
        });
    }

    public function down(): void
    {
        Schema::table('short_comments', function (Blueprint $table) {
            $table->dropColumn('canal_id');
        });
    }
};
