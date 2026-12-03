<?php

namespace Tests\Feature\Api\Linha;

use App\Models\LinhaComment;
use App\Models\LinhaPost;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class LinhaCommentsTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_lista_comentarios_reais_do_post(): void
    {
        $post = LinhaPost::factory()->create();
        $author = User::factory()->create(['name' => 'Autor Teste']);
        $comment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $author->id,
            'body' => 'Comentário principal',
        ]);
        LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $this->user->id,
            'parent_id' => $comment->id,
            'body' => 'Resposta real',
        ]);

        $response = $this->actingAs($this->user)->getJson("/api/linha/{$post->uuid}/comments");

        $response->assertOk()
            ->assertJsonPath('meta.total', 1)
            ->assertJsonPath('data.0.body', 'Comentário principal')
            ->assertJsonPath('data.0.replies.0.body', 'Resposta real');
    }

    public function test_cria_comentario_e_resposta(): void
    {
        $post = LinhaPost::factory()->create();

        $commentResponse = $this->actingAs($this->user)->postJson("/api/linha/{$post->uuid}/comments", [
            'body' => 'Primeiro comentário',
        ]);

        $commentResponse->assertCreated()
            ->assertJsonPath('data.body', 'Primeiro comentário');

        $commentId = $commentResponse->json('data.id');

        $replyResponse = $this->actingAs($this->user)->postJson("/api/linha/{$post->uuid}/comments", [
            'body' => 'Minha resposta',
            'parent_comment_id' => $commentId,
        ]);

        $replyResponse->assertCreated()
            ->assertJsonPath('data.parent_comment_id', $commentId)
            ->assertJsonPath('data.body', 'Minha resposta');
    }

    public function test_curtir_comentario_altera_contagem_real(): void
    {
        $post = LinhaPost::factory()->create();
        $comment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => User::factory()->create()->id,
            'body' => 'Curtir este comentário',
        ]);

        $like = $this->actingAs($this->user)->postJson("/api/linha/comments/{$comment->uuid}/like");
        $like->assertOk()
            ->assertJsonPath('data.liked', true)
            ->assertJsonPath('data.likes_count', 1);

        $unlike = $this->actingAs($this->user)->postJson("/api/linha/comments/{$comment->uuid}/like");
        $unlike->assertOk()
            ->assertJsonPath('data.liked', false)
            ->assertJsonPath('data.likes_count', 0);

        $this->assertDatabaseCount('linha_comment_likes', 0);
    }

    public function test_nao_permite_responder_uma_resposta(): void
    {
        $post = LinhaPost::factory()->create();
        $root = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $this->user->id,
            'body' => 'Raiz',
        ]);
        $reply = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $this->user->id,
            'parent_id' => $root->id,
            'body' => 'Resposta',
        ]);

        $response = $this->actingAs($this->user)->postJson("/api/linha/{$post->uuid}/comments", [
            'body' => 'Resposta da resposta',
            'parent_comment_id' => $reply->uuid,
        ]);

        $response->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_apagar_comentario_e_soft_delete_nao_hard_delete(): void
    {
        $post = LinhaPost::factory()->create();
        $comment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $this->user->id,
            'body' => 'Vou apagar',
        ]);

        $this->actingAs($this->user)
            ->deleteJson("/api/linha/comments/{$comment->uuid}")
            ->assertOk()
            ->assertJsonPath('data.deleted', true);

        $this->assertSoftDeleted('linha_comments', ['id' => $comment->id]);
    }

    public function test_apagar_comentario_com_respostas_de_terceiro_preserva_as_respostas(): void
    {
        $post = LinhaPost::factory()->create();
        $author = $this->user;
        $comment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $author->id,
            'body' => 'Comentário original',
        ]);
        $otherUser = User::factory()->create();
        $reply = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $otherUser->id,
            'parent_id' => $comment->id,
            'body' => 'Resposta de outra pessoa',
        ]);

        $this->actingAs($author)
            ->deleteJson("/api/linha/comments/{$comment->uuid}")
            ->assertOk()
            ->assertJsonPath('data.deleted', true);

        $this->assertDatabaseHas('linha_comments', [
            'id' => $reply->id,
            'body' => 'Resposta de outra pessoa',
            'deleted_at' => null,
        ]);

        $response = $this->actingAs($otherUser)
            ->getJson("/api/linha/{$post->uuid}/comments")
            ->assertOk();

        $response->assertJsonPath('data.0.id', $comment->uuid)
            ->assertJsonPath('data.0.body', null)
            ->assertJsonPath('data.0.is_deleted', true)
            ->assertJsonPath('data.0.author', null)
            ->assertJsonPath('data.0.replies.0.body', 'Resposta de outra pessoa')
            ->assertJsonPath('data.0.replies.0.is_deleted', false);
    }

    public function test_comentario_apagado_sem_respostas_some_da_listagem(): void
    {
        $post = LinhaPost::factory()->create();
        $comment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $this->user->id,
            'body' => 'Sem respostas',
        ]);

        $this->actingAs($this->user)
            ->deleteJson("/api/linha/comments/{$comment->uuid}")
            ->assertOk();

        $this->actingAs($this->user)
            ->getJson("/api/linha/{$post->uuid}/comments")
            ->assertOk()
            ->assertJsonPath('meta.total', 0);
    }

    public function test_usuario_pode_apagar_apenas_o_proprio_comentario(): void
    {
        $post = LinhaPost::factory()->create();
        $ownComment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $this->user->id,
            'body' => 'Comentário meu',
        ]);
        $otherComment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => User::factory()->create()->id,
            'body' => 'Comentário de outra pessoa',
        ]);

        $this->actingAs($this->user)
            ->deleteJson("/api/linha/comments/{$ownComment->uuid}")
            ->assertOk()
            ->assertJsonPath('data.deleted', true);

        $this->actingAs($this->user)
            ->deleteJson("/api/linha/comments/{$otherComment->uuid}")
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_denunciar_comentario_persiste_no_banco(): void
    {
        $post = LinhaPost::factory()->create();
        $author = User::factory()->create();
        $comment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $author->id,
            'body' => 'Comentário denunciável',
        ]);

        $this->actingAs($this->user)
            ->postJson("/api/linha/comments/{$comment->uuid}/report", ['reason' => 'spam'])
            ->assertOk()
            ->assertJsonPath('data.reported', true);

        $this->assertDatabaseHas('linha_comment_reports', [
            'reporter_id' => $this->user->id,
            'comment_id' => $comment->id,
            'linha_post_id' => $post->id,
            'reason' => 'spam',
            'status' => 'pending',
        ]);
    }

    public function test_nao_pode_denunciar_o_proprio_comentario(): void
    {
        $post = LinhaPost::factory()->create();
        $comment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $this->user->id,
            'body' => 'Meu comentário',
        ]);

        $this->actingAs($this->user)
            ->postJson("/api/linha/comments/{$comment->uuid}/report", ['reason' => 'spam'])
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');

        $this->assertDatabaseCount('linha_comment_reports', 0);
    }

    public function test_denuncia_duplicada_nao_duplica_registro(): void
    {
        $post = LinhaPost::factory()->create();
        $author = User::factory()->create();
        $comment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $author->id,
            'body' => 'Comentário denunciável',
        ]);

        $this->actingAs($this->user)
            ->postJson("/api/linha/comments/{$comment->uuid}/report", ['reason' => 'spam'])
            ->assertOk();
        $this->actingAs($this->user)
            ->postJson("/api/linha/comments/{$comment->uuid}/report", ['reason' => 'offensive'])
            ->assertOk();

        $this->assertDatabaseCount('linha_comment_reports', 1);
        $this->assertDatabaseHas('linha_comment_reports', [
            'reporter_id' => $this->user->id,
            'comment_id' => $comment->id,
            'reason' => 'spam',
        ]);
    }

    public function test_motivo_invalido_retorna_422(): void
    {
        $post = LinhaPost::factory()->create();
        $author = User::factory()->create();
        $comment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $author->id,
            'body' => 'Comentário denunciável',
        ]);

        $this->actingAs($this->user)
            ->postJson("/api/linha/comments/{$comment->uuid}/report", ['reason' => 'motivo-invalido'])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_feed_reflete_comments_count_real(): void
    {
        $post = LinhaPost::factory()->create();
        LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $this->user->id,
            'body' => 'Comentário 1',
        ]);
        LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $this->user->id,
            'body' => 'Comentário 2',
        ]);

        $this->actingAs($this->user)
            ->getJson('/api/linha/feed')
            ->assertOk()
            ->assertJsonPath('data.0.comments_count', 2);
    }
}
