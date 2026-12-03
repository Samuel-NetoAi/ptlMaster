<?php

namespace Tests\Feature\Api\Shorts;

use App\Models\Canal;
use App\Models\Content;
use App\Models\ShortComment;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Achado crítico da auditoria de multi-tenancy (2026-08-06,
 * .specs/canais-multi-tenant-painel-inicial.md): antes de `ShortComment`
 * ganhar `canal_id`/`BelongsToCanal`, `toggleLike`/`report`/`destroy`
 * resolviam `{comment}` por route-model-binding sem nenhum `CanalScope` —
 * um usuário no canal B curtia/denunciava comentário de short do canal A só
 * sabendo o uuid.
 */
class ShortCommentCanalScopingTest extends TestCase
{
    use RefreshDatabase;

    public function test_usuario_de_outro_canal_nao_curte_comentario_alheio(): void
    {
        $comment = $this->createCommentInOtherCanal();
        $user = User::factory()->create();

        // Header X-Canal injetado por padrão pelo TestCase aponta pro
        // $this->defaultCanal — diferente do canal do comentário.
        $this->actingAs($user)
            ->postJson("/api/shorts/comments/{$comment->uuid}/like")
            ->assertStatus(404);

        $this->assertDatabaseCount('short_comment_likes', 0);
    }

    public function test_usuario_de_outro_canal_nao_denuncia_comentario_alheio(): void
    {
        $comment = $this->createCommentInOtherCanal();
        $user = User::factory()->create();

        $this->actingAs($user)
            ->postJson("/api/shorts/comments/{$comment->uuid}/report", ['reason' => 'spam'])
            ->assertStatus(404);

        $this->assertDatabaseCount('short_comment_reports', 0);
    }

    public function test_usuario_do_mesmo_canal_ainda_consegue_curtir(): void
    {
        $short = Content::factory()->create(['type' => 'short', 'canal_id' => $this->defaultCanal->id]);
        $autor = User::factory()->create();
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $autor->id,
            'canal_id' => $this->defaultCanal->id,
            'body' => 'Comentario do meu canal',
        ]);

        $user = User::factory()->create();

        $this->actingAs($user)
            ->postJson("/api/shorts/comments/{$comment->uuid}/like")
            ->assertOk()
            ->assertJsonPath('data.liked', true);
    }

    private function createCommentInOtherCanal(): ShortComment
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $short = Content::factory()->create(['type' => 'short', 'canal_id' => $outroCanal->id]);
        $autor = User::factory()->create();

        // canal_id não é mass-assignable (de propósito), então não dá pra
        // passar no array de create() — mesmo padrão de
        // Tests\Feature\Api\Tenancy\CanalScopingTest (watchlist/progress):
        // atribuído por fora antes do save(), senão herdaria o
        // CanalContext ambiente do teste (o canal default).
        $comment = new ShortComment([
            'content_id' => $short->id,
            'user_id' => $autor->id,
            'body' => 'Comentario de outro canal',
        ]);
        $comment->canal_id = $outroCanal->id;
        $comment->save();

        return $comment;
    }
}
