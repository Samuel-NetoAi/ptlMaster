<?php

namespace Tests\Feature\Api\Linha;

use App\Models\Canal;
use App\Models\LinhaComment;
use App\Models\LinhaPost;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Fase 2 do rollout de canal_id (07/08) — mesmo achado crítico que motivou
 * ShortCommentCanalScopingTest em 2026-08-06: antes deste fix,
 * toggleLike/report/destroy/index/store de LinhaCommentController resolviam
 * {post}/{comment} por route-model-binding direto, sem nenhum CanalScope
 * filtrando — um usuário no canal B conseguia curtir/denunciar/tentar
 * apagar comentário de post da Linha do canal A só sabendo o uuid.
 */
class LinhaCommentCanalScopingTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    private function createCommentInOtherCanal(): LinhaComment
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $post = LinhaPost::factory()->create(['canal_id' => $outroCanal->id]);
        $autor = User::factory()->create();

        // canal_id não é mass-assignable (de propósito) — atribuído por fora
        // antes do save(), senão herdaria o CanalContext ambiente do teste
        // (o canal default). Mesmo padrão de
        // ShortCommentCanalScopingTest::createCommentInOtherCanal.
        $comment = new LinhaComment([
            'linha_post_id' => $post->id,
            'user_id' => $autor->id,
            'body' => 'Comentario de outro canal',
        ]);
        $comment->canal_id = $outroCanal->id;
        $comment->save();

        return $comment;
    }

    public function test_usuario_de_outro_canal_nao_curte_comentario_alheio(): void
    {
        $comment = $this->createCommentInOtherCanal();

        $this->actingAs($this->user)
            ->postJson("/api/linha/comments/{$comment->uuid}/like")
            ->assertStatus(404);

        $this->assertDatabaseCount('linha_comment_likes', 0);
    }

    public function test_usuario_de_outro_canal_nao_denuncia_comentario_alheio(): void
    {
        $comment = $this->createCommentInOtherCanal();

        $this->actingAs($this->user)
            ->postJson("/api/linha/comments/{$comment->uuid}/report", ['reason' => 'spam'])
            ->assertStatus(404);

        $this->assertDatabaseCount('linha_comment_reports', 0);
    }

    public function test_autor_de_outro_canal_nao_apaga_comentario_de_la_pelo_canal_ativo(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $post = LinhaPost::factory()->create(['canal_id' => $outroCanal->id]);

        $comment = new LinhaComment([
            'linha_post_id' => $post->id,
            'user_id' => $this->user->id,
            'body' => 'Meu comentario em outro canal',
        ]);
        $comment->canal_id = $outroCanal->id;
        $comment->save();

        // Mesmo sendo o autor, o lookup manual (CanalScope) já filtra pelo
        // canal ativo antes de qualquer checagem de dono — 404, não 403.
        $this->actingAs($this->user)
            ->deleteJson("/api/linha/comments/{$comment->uuid}")
            ->assertStatus(404);

        $this->assertDatabaseHas('linha_comments', ['id' => $comment->id, 'deleted_at' => null]);
    }

    public function test_index_de_comentarios_de_post_de_outro_canal_retorna_404(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $post = LinhaPost::factory()->create(['canal_id' => $outroCanal->id]);

        $this->actingAs($this->user)
            ->getJson("/api/linha/{$post->uuid}/comments")
            ->assertStatus(404);
    }

    public function test_store_de_comentario_em_post_de_outro_canal_retorna_404(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $post = LinhaPost::factory()->create(['canal_id' => $outroCanal->id]);

        $this->actingAs($this->user)
            ->postJson("/api/linha/{$post->uuid}/comments", ['body' => 'tentando comentar'])
            ->assertStatus(404);

        $this->assertDatabaseCount('linha_comments', 0);
    }

    public function test_usuario_do_mesmo_canal_ainda_consegue_curtir(): void
    {
        $post = LinhaPost::factory()->create(['canal_id' => $this->defaultCanal->id]);
        $autor = User::factory()->create();
        $comment = new LinhaComment([
            'linha_post_id' => $post->id,
            'user_id' => $autor->id,
            'body' => 'Comentario do meu canal',
        ]);
        $comment->canal_id = $this->defaultCanal->id;
        $comment->save();

        $this->actingAs($this->user)
            ->postJson("/api/linha/comments/{$comment->uuid}/like")
            ->assertOk()
            ->assertJsonPath('data.liked', true);
    }
}
