<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\Content;
use App\Models\Scopes\PublishedScope;
use App\Models\Season;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Superfície ampla da autorização por canal (item 3) — além do que já é
 * coberto em AdminRolePermissionsTest (criação de content/short): index
 * escopado, Season/Episode herdando a checagem do canal do content pai, e o
 * caso de reorder cobrindo vários registros de canais diferentes.
 */
class AdminCanalAuthorizationTest extends TestCase
{
    use RefreshDatabase;

    private Canal $canalB;

    protected function setUp(): void
    {
        parent::setUp();
        $this->canalB = Canal::factory()->create(['slug' => 'canal-b']);
    }

    // ── index escopado ───────────────────────────────────────────────────────

    public function test_admin_contents_index_escopado_aos_canais_do_editor(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        Content::factory()->movie()->create(['title' => 'Do meu canal', 'canal_id' => $this->defaultCanal->id]);
        Content::factory()->movie()->create(['title' => 'De outro canal', 'canal_id' => $this->canalB->id]);

        $response = $this->actingAs($editor)->getJson('/api/admin/contents');

        $titles = collect($response->json('data'))->pluck('title');
        $this->assertContains('Do meu canal', $titles->all());
        $this->assertNotContains('De outro canal', $titles->all());
    }

    public function test_admin_contents_index_super_admin_ve_todos_os_canais(): void
    {
        $super = User::factory()->admin()->create();

        Content::factory()->movie()->create(['title' => 'Canal A', 'canal_id' => $this->defaultCanal->id]);
        Content::factory()->movie()->create(['title' => 'Canal B', 'canal_id' => $this->canalB->id]);

        $response = $this->actingAs($super)->getJson('/api/admin/contents');

        $titles = collect($response->json('data'))->pluck('title');
        $this->assertContains('Canal A', $titles->all());
        $this->assertContains('Canal B', $titles->all());
    }

    public function test_admin_shorts_index_escopado_aos_canais_do_editor(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        $this->createShort('Short do meu canal', $this->defaultCanal->id);
        $this->createShort('Short de outro canal', $this->canalB->id);

        $response = $this->actingAs($editor)->getJson('/api/admin/shorts');

        $titles = collect($response->json('data'))->pluck('title');
        $this->assertContains('Short do meu canal', $titles->all());
        $this->assertNotContains('Short de outro canal', $titles->all());
    }

    // ── Season/Episode herdam a checagem do canal do content pai ────────────

    public function test_editor_sem_acesso_ao_canal_nao_cria_temporada(): void
    {
        $editor = User::factory()->editor()->create();
        $series = Content::factory()->series()->create(['canal_id' => $this->canalB->id]);

        $this->actingAs($editor)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons", [
                'number' => 1,
                'title' => 'Temporada 1',
                'release_year' => 2026,
            ])
            ->assertStatus(403);

        $this->assertDatabaseCount('seasons', 0);
    }

    public function test_editor_com_acesso_ao_canal_cria_temporada(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->canalB->id);
        $series = Content::factory()->series()->create(['canal_id' => $this->canalB->id]);

        $this->actingAs($editor)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons", [
                'number' => 1,
                'title' => 'Temporada 1',
                'release_year' => 2026,
            ])
            ->assertStatus(201);
    }

    public function test_editor_sem_acesso_ao_canal_nao_cria_episodio(): void
    {
        $editor = User::factory()->editor()->create();
        $series = Content::factory()->series()->create(['canal_id' => $this->canalB->id]);
        $season = Season::factory()->for($series)->create(['canal_id' => $this->canalB->id]);

        $this->actingAs($editor)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes", [
                'number' => 1,
                'title' => 'Episódio 1',
                'duration_minutes' => 40,
            ])
            ->assertStatus(403);
    }

    public function test_editor_sem_acesso_ao_canal_nao_atualiza_temporada_existente(): void
    {
        $editor = User::factory()->editor()->create();
        $series = Content::factory()->series()->create(['canal_id' => $this->canalB->id]);
        $season = Season::factory()->for($series)->create(['canal_id' => $this->canalB->id]);

        $this->actingAs($editor)
            ->putJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}", ['title' => 'Novo título'])
            ->assertStatus(403);
    }

    // ── Reorder de shorts cobrindo canais diferentes ─────────────────────────

    public function test_reorder_shorts_barra_operacao_inteira_se_um_short_for_de_outro_canal(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        $meuShort = $this->createShort('Meu short', $this->defaultCanal->id, ['feed_order' => 10]);
        $outroShort = $this->createShort('Outro short', $this->canalB->id, ['feed_order' => 20]);

        $this->actingAs($editor)
            ->patchJson('/api/admin/shorts/reorder', ['ids' => [$outroShort->uuid, $meuShort->uuid]])
            ->assertStatus(403);

        // Nada foi reordenado — operação é tudo ou nada.
        $this->assertDatabaseHas('contents', ['uuid' => $meuShort->uuid, 'feed_order' => 10]);
    }

    /**
     * canal_id não é mass-assignable (auditoria #3) — não dá pra passar via
     * factory()->make([...])->toArray(), precisa ser atribuído por fora,
     * antes do save().
     */
    private function createShort(string $title, int $canalId, array $attributes = []): Content
    {
        $content = Content::withoutGlobalScope(PublishedScope::class)
            ->newModelInstance(array_merge([
                'type' => 'short',
                'title' => $title,
                'release_year' => 2026,
            ], $attributes));
        $content->canal_id = $canalId;
        $content->save();

        return $content;
    }
}
