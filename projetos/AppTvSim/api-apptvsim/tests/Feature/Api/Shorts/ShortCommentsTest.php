<?php

namespace Tests\Feature\Api\Shorts;

use App\Models\Content;
use App\Models\ShortComment;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ShortCommentsTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_criacao_de_comentario_bloqueia_flood_de_spam(): void
    {
        $short = Content::factory()->create(['type' => 'short']);

        for ($i = 0; $i < 20; $i++) {
            $this->actingAs($this->user)
                ->postJson("/api/shorts/{$short->uuid}/comments", ['body' => "Comentario {$i}"])
                ->assertCreated();
        }

        $this->actingAs($this->user)
            ->postJson("/api/shorts/{$short->uuid}/comments", ['body' => 'Passou do teto'])
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS');
    }

    public function test_denuncia_de_comentario_tem_teto_proprio_mais_baixo(): void
    {
        // Denuncia e idempotente por (denunciante, comentario), entao ninguem
        // inunda o mesmo alvo — mas da pra denunciar muitos comentarios
        // distintos e poluir a fila de moderacao. Teto proprio, bem abaixo do
        // social.write, porque denunciar e raro no uso real.
        $short = Content::factory()->create(['type' => 'short']);
        $autor = User::factory()->create();
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $autor->id,
            'body' => 'Comentario alheio',
        ]);

        for ($i = 0; $i < 10; $i++) {
            $this->actingAs($this->user)
                ->postJson("/api/shorts/comments/{$comment->uuid}/report", ['reason' => 'spam'])
                ->assertOk();
        }

        $this->actingAs($this->user)
            ->postJson("/api/shorts/comments/{$comment->uuid}/report", ['reason' => 'spam'])
            ->assertStatus(429);
    }

    public function test_lista_comentarios_reais_do_short(): void
    {
        $short = Content::factory()->create(['type' => 'short']);
        $author = User::factory()->create(['name' => 'Autor Teste']);
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $author->id,
            'body' => 'Comentário principal',
        ]);
        ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
            'parent_id' => $comment->id,
            'body' => 'Resposta real',
        ]);

        $response = $this->actingAs($this->user)->getJson("/api/shorts/{$short->uuid}/comments");

        $response->assertOk()
            ->assertJsonPath('meta.total', 1)
            ->assertJsonPath('data.0.body', 'Comentário principal')
            ->assertJsonPath('data.0.replies.0.body', 'Resposta real');
    }

    public function test_cria_comentario_e_resposta(): void
    {
        $short = Content::factory()->create(['type' => 'short']);

        $commentResponse = $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/comments", [
            'body' => 'Primeiro comentário',
        ]);

        $commentResponse->assertCreated()
            ->assertJsonPath('data.body', 'Primeiro comentário');

        $commentId = $commentResponse->json('data.id');

        $replyResponse = $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/comments", [
            'body' => 'Minha resposta',
            'parent_comment_id' => $commentId,
        ]);

        $replyResponse->assertCreated()
            ->assertJsonPath('data.parent_comment_id', $commentId)
            ->assertJsonPath('data.body', 'Minha resposta');
    }

    public function test_curtir_comentario_altera_contagem_real(): void
    {
        $short = Content::factory()->create(['type' => 'short']);
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => User::factory()->create()->id,
            'body' => 'Curtir este comentário',
        ]);

        $like = $this->actingAs($this->user)->postJson("/api/shorts/comments/{$comment->uuid}/like");
        $like->assertOk()
            ->assertJsonPath('data.liked', true)
            ->assertJsonPath('data.likes_count', 1);

        $unlike = $this->actingAs($this->user)->postJson("/api/shorts/comments/{$comment->uuid}/like");
        $unlike->assertOk()
            ->assertJsonPath('data.liked', false)
            ->assertJsonPath('data.likes_count', 0);

        $this->assertDatabaseCount('short_comment_likes', 0);
    }

    public function test_nao_permte_responder_uma_resposta(): void
    {
        $short = Content::factory()->create(['type' => 'short']);
        $root = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
            'body' => 'Raiz',
        ]);
        $reply = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
            'parent_id' => $root->id,
            'body' => 'Resposta',
        ]);

        $response = $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/comments", [
            'body' => 'Resposta da resposta',
            'parent_comment_id' => $reply->uuid,
        ]);

        $response->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_apagar_comentario_e_soft_delete_nao_hard_delete(): void
    {
        $short = Content::factory()->create(['type' => 'short']);
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
            'body' => 'Vou apagar',
        ]);

        $this->actingAs($this->user)
            ->deleteJson("/api/shorts/comments/{$comment->uuid}")
            ->assertOk()
            ->assertJsonPath('data.deleted', true);

        $this->assertSoftDeleted('short_comments', ['id' => $comment->id]);
    }

    public function test_apagar_comentario_com_respostas_de_terceiro_preserva_as_respostas(): void
    {
        // #10 da auditoria: parent_id tinha cascadeOnDelete — apagar o pai
        // destruía as respostas de outros usuários junto.
        $short = Content::factory()->create(['type' => 'short']);
        $author = $this->user;
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $author->id,
            'body' => 'Comentário original',
        ]);
        $otherUser = User::factory()->create();
        $reply = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $otherUser->id,
            'parent_id' => $comment->id,
            'body' => 'Resposta de outra pessoa',
        ]);

        $this->actingAs($author)
            ->deleteJson("/api/shorts/comments/{$comment->uuid}")
            ->assertOk()
            ->assertJsonPath('data.deleted', true);

        // A resposta de terceiro continua intacta no banco (não apagada).
        $this->assertDatabaseHas('short_comments', [
            'id' => $reply->id,
            'body' => 'Resposta de outra pessoa',
            'deleted_at' => null,
        ]);

        // O pai aparece como placeholder — corpo/autor ocultos — mas a
        // resposta continua visível e íntegra na listagem.
        $response = $this->actingAs($otherUser)
            ->getJson("/api/shorts/{$short->uuid}/comments")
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
        $short = Content::factory()->create(['type' => 'short']);
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
            'body' => 'Sem respostas',
        ]);

        $this->actingAs($this->user)
            ->deleteJson("/api/shorts/comments/{$comment->uuid}")
            ->assertOk();

        $this->actingAs($this->user)
            ->getJson("/api/shorts/{$short->uuid}/comments")
            ->assertOk()
            ->assertJsonPath('meta.total', 0);
    }

    public function test_usuario_pode_apagar_apenas_o_proprio_comentario(): void
    {
        $short = Content::factory()->create(['type' => 'short']);
        $ownComment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
            'body' => 'Comentário meu',
        ]);
        $otherComment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => User::factory()->create()->id,
            'body' => 'Comentário de outra pessoa',
        ]);

        $this->actingAs($this->user)
            ->deleteJson("/api/shorts/comments/{$ownComment->uuid}")
            ->assertOk()
            ->assertJsonPath('data.deleted', true);

        $this->actingAs($this->user)
            ->deleteJson("/api/shorts/comments/{$otherComment->uuid}")
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_denunciar_comentario_persiste_no_banco(): void
    {
        $short = Content::factory()->create(['type' => 'short']);
        $author = User::factory()->create();
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $author->id,
            'body' => 'Comentário denunciável',
        ]);

        $this->actingAs($this->user)
            ->postJson("/api/shorts/comments/{$comment->uuid}/report", ['reason' => 'spam'])
            ->assertOk()
            ->assertJsonPath('data.reported', true);

        $this->assertDatabaseHas('short_comment_reports', [
            'reporter_id' => $this->user->id,
            'comment_id' => $comment->id,
            'content_id' => $short->id,
            'reason' => 'spam',
            'status' => 'pending',
        ]);
    }

    public function test_nao_pode_denunciar_o_proprio_comentario(): void
    {
        $short = Content::factory()->create(['type' => 'short']);
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
            'body' => 'Meu comentário',
        ]);

        $this->actingAs($this->user)
            ->postJson("/api/shorts/comments/{$comment->uuid}/report", ['reason' => 'spam'])
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');

        $this->assertDatabaseCount('short_comment_reports', 0);
    }

    public function test_denuncia_duplicada_nao_duplica_registro(): void
    {
        $short = Content::factory()->create(['type' => 'short']);
        $author = User::factory()->create();
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $author->id,
            'body' => 'Comentário denunciável',
        ]);

        $this->actingAs($this->user)
            ->postJson("/api/shorts/comments/{$comment->uuid}/report", ['reason' => 'spam'])
            ->assertOk();
        $this->actingAs($this->user)
            ->postJson("/api/shorts/comments/{$comment->uuid}/report", ['reason' => 'offensive'])
            ->assertOk();

        // createOrFirst — segunda denúncia do mesmo usuário não cria linha
        // nova nem sobrescreve o motivo original.
        $this->assertDatabaseCount('short_comment_reports', 1);
        $this->assertDatabaseHas('short_comment_reports', [
            'reporter_id' => $this->user->id,
            'comment_id' => $comment->id,
            'reason' => 'spam',
        ]);
    }

    public function test_motivo_invalido_retorna_422(): void
    {
        $short = Content::factory()->create(['type' => 'short']);
        $author = User::factory()->create();
        $comment = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $author->id,
            'body' => 'Comentário denunciável',
        ]);

        $this->actingAs($this->user)
            ->postJson("/api/shorts/comments/{$comment->uuid}/report", ['reason' => 'motivo-invalido'])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }
}
