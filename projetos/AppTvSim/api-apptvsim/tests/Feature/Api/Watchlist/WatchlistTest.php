<?php

namespace Tests\Feature\Api\Watchlist;

use App\Models\Content;
use App\Models\User;
use App\Models\WatchlistItem;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class WatchlistTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_lista_watchlist_do_usuario_autenticado(): void
    {
        $content = Content::factory()->movie()->create(['title' => 'Meu Filme']);
        WatchlistItem::query()->create([
            'user_id' => $this->user->id,
            'content_id' => $content->uuid,
        ]);

        $this->actingAs($this->user)
            ->getJson('/api/watchlist')
            ->assertOk()
            ->assertJsonPath('data.0.content_id', $content->uuid)
            ->assertJsonPath('data.0.content.title', 'Meu Filme')
            ->assertJsonPath('meta.total', 1);
    }

    public function test_lista_nao_inclui_short(): void
    {
        $filme = Content::factory()->movie()->create(['title' => 'Filme normal']);
        WatchlistItem::query()->create(['user_id' => $this->user->id, 'content_id' => $filme->uuid]);

        $short = Content::factory()->create(['type' => 'short', 'title' => 'Short vazado']);
        WatchlistItem::query()->create(['user_id' => $this->user->id, 'content_id' => $short->uuid]);

        $this->actingAs($this->user)
            ->getJson('/api/watchlist')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.content_id', $filme->uuid);
    }

    public function test_adiciona_item_de_forma_idempotente(): void
    {
        $content = Content::factory()->movie()->create(['title' => 'Horizonte em Chamas']);

        $this->actingAs($this->user)
            ->postJson('/api/watchlist', ['content_id' => $content->uuid])
            ->assertOk()
            ->assertJsonPath('data.content_id', $content->uuid)
            ->assertJsonPath('data.content.title', 'Horizonte em Chamas');

        $this->actingAs($this->user)
            ->postJson('/api/watchlist', ['content_id' => $content->uuid])
            ->assertOk();

        $this->assertDatabaseCount('watchlist_items', 1);
    }

    public function test_remove_item_de_forma_idempotente(): void
    {
        $content = Content::factory()->create();
        WatchlistItem::query()->create([
            'user_id' => $this->user->id,
            'content_id' => $content->uuid,
        ]);

        $this->actingAs($this->user)
            ->deleteJson("/api/watchlist/{$content->uuid}")
            ->assertOk()
            ->assertJsonPath('data.removed', true);

        $this->actingAs($this->user)
            ->deleteJson("/api/watchlist/{$content->uuid}")
            ->assertOk()
            ->assertJsonPath('data.removed', true);
    }

    public function test_verifica_status_na_watchlist(): void
    {
        $contentIn = Content::factory()->create();
        $contentOut = Content::factory()->create();

        WatchlistItem::query()->create([
            'user_id' => $this->user->id,
            'content_id' => $contentIn->uuid,
        ]);

        $this->actingAs($this->user)
            ->getJson("/api/watchlist/check/{$contentIn->uuid}")
            ->assertOk()
            ->assertJsonPath('data.in_watchlist', true);

        $this->actingAs($this->user)
            ->getJson("/api/watchlist/check/{$contentOut->uuid}")
            ->assertOk()
            ->assertJsonPath('data.in_watchlist', false);
    }

    public function test_retorna_404_para_conteudo_inexistente_no_add(): void
    {
        $this->actingAs($this->user)
            ->postJson('/api/watchlist', ['content_id' => 'uuid-que-nao-existe'])
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'NOT_FOUND');
    }

    public function test_nao_lista_item_de_conteudo_despublicado(): void
    {
        $content = Content::factory()->create();
        WatchlistItem::query()->create([
            'user_id' => $this->user->id,
            'content_id' => $content->uuid,
        ]);

        $content->update(['is_published' => false]);

        $this->actingAs($this->user)
            ->getJson('/api/watchlist')
            ->assertOk()
            ->assertJsonPath('meta.total', 0);
    }

    public function test_nao_lista_item_de_conteudo_deletado(): void
    {
        $content = Content::factory()->create();
        WatchlistItem::query()->create([
            'user_id' => $this->user->id,
            'content_id' => $content->uuid,
        ]);

        $content->delete();

        $this->actingAs($this->user)
            ->getJson('/api/watchlist')
            ->assertOk()
            ->assertJsonPath('meta.total', 0);
    }

    public function test_id_da_entrada_e_uuid_nao_o_id_interno_autoincrement(): void
    {
        $content = Content::factory()->movie()->create();
        $item = WatchlistItem::query()->create([
            'user_id' => $this->user->id,
            'content_id' => $content->uuid,
        ]);

        $id = $this->actingAs($this->user)
            ->getJson('/api/watchlist')
            ->assertOk()
            ->json('data.0.id');

        $this->assertNotSame((string) $item->id, $id);
        $this->assertMatchesRegularExpression(
            '/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i',
            $id,
        );
    }

    public function test_nao_lista_itens_de_outro_usuario(): void
    {
        $otherUser = User::factory()->create();
        $content = Content::factory()->create();
        WatchlistItem::query()->create([
            'user_id' => $otherUser->id,
            'content_id' => $content->uuid,
        ]);

        $this->actingAs($this->user)
            ->getJson('/api/watchlist')
            ->assertOk()
            ->assertJsonPath('meta.total', 0);
    }
}
