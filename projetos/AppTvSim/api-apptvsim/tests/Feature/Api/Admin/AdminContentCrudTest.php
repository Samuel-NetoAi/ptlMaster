<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\Category;
use App\Models\Content;
use App\Models\Scopes\PublishedScope;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class AdminContentCrudTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    protected function setUp(): void
    {
        parent::setUp();
        $this->admin = User::factory()->admin()->create();
    }

    public function test_admin_can_create_update_and_clear_detail_metadata(): void
    {
        $metadata = [
            'participants' => ['Pessoa A'], 'producers' => ['Pessoa B'],
            'production_company' => 'Empresa A', 'rating_descriptors' => ['Violência'],
            'rating_reason' => 'Contém cenas de violência.',
        ];
        $response = $this->actingAs($this->admin)->postJson('/api/admin/contents', [
            'title' => 'Ficha técnica', 'type' => 'series', 'release_year' => 2026,
            'canal' => $this->defaultCanal->uuid, ...$metadata,
        ])->assertCreated();
        foreach ($metadata as $key => $value) {
            $response->assertJsonPath("data.{$key}", $value);
        }
        $id = $response->json('data.id');
        $this->actingAs($this->admin)->putJson("/api/admin/contents/{$id}", [
            'producers' => ['Pessoa C'],
        ])->assertOk()->assertJsonPath('data.producers', ['Pessoa C'])
            ->assertJsonPath('data.participants', ['Pessoa A']);
        $this->actingAs($this->admin)->putJson("/api/admin/contents/{$id}", [
            'participants' => [], 'producers' => [], 'production_company' => null,
            'rating_descriptors' => [], 'rating_reason' => null,
        ])->assertOk()->assertJsonPath('data.participants', [])
            ->assertJsonPath('data.production_company', null)->assertJsonPath('data.rating_reason', null);
    }

    public function test_admin_rejects_invalid_detail_metadata(): void
    {
        $content = Content::factory()->movie()->create();
        $this->actingAs($this->admin)->putJson("/api/admin/contents/{$content->uuid}", [
            'participants' => 'not an array', 'producers' => [123],
            'production_company' => str_repeat('x', 256),
            'rating_descriptors' => [str_repeat('x', 101)],
            'rating_reason' => str_repeat('x', 5001),
        ])->assertUnprocessable()->assertJsonValidationErrors([
            'participants', 'producers.0', 'production_company', 'rating_descriptors.0', 'rating_reason',
        ], 'error.details');
    }

    public function test_upload_title_artwork_preserves_cover_and_replaces_only_title_file(): void
    {
        Storage::fake('public');
        $content = Content::factory()->movie()->create([
            'thumbnail_url' => 'https://example.com/cover.png',
        ]);
        $old = "images/content/{$content->uuid}/title/old-title.png";
        Storage::disk('public')->put($old, 'previous');
        $content->update(['title_artwork_url' => $old]);
        $this->actingAs($this->admin)->post("/api/admin/contents/{$content->uuid}/title-artwork", [
            'image' => UploadedFile::fake()->image('title.png', 800, 300),
        ])->assertOk()->assertJsonStructure(['data' => ['title_artwork_url']]);
        $content->refresh();
        Storage::disk('public')->assertExists($content->getRawOriginal('title_artwork_url'));
        Storage::disk('public')->assertMissing($old);
        $this->assertSame('https://example.com/cover.png', $content->thumbnail_url);
    }

    public function test_invalid_title_upload_keeps_previous_artwork(): void
    {
        Storage::fake('public');
        Storage::disk('public')->put('images/old-title.png', 'previous');
        $content = Content::factory()->movie()->create(['title_artwork_url' => 'images/old-title.png']);
        $this->actingAs($this->admin)->postJson("/api/admin/contents/{$content->uuid}/title-artwork", [
            'image' => UploadedFile::fake()->create('title.txt', 1, 'text/plain'),
        ])->assertUnprocessable();
        Storage::disk('public')->assertExists('images/old-title.png');
        $this->assertSame('images/old-title.png', $content->fresh()->getRawOriginal('title_artwork_url'));
    }

    /**
     * Achado de baixa severidade da auditoria de multi-tenancy (2026-08-06):
     * super_admin com vários canais não tinha como restringir a listagem a
     * um só (o front-end de admin também ganhou o dropdown correspondente).
     */
    public function test_filtra_listagem_por_canal(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        Content::factory()->movie()->create(['title' => 'Do canal padrão', 'canal_id' => $this->defaultCanal->id]);
        Content::factory()->movie()->create(['title' => 'Do outro canal', 'canal_id' => $outroCanal->id]);

        $response = $this->actingAs($this->admin)->getJson('/api/admin/contents?canal='.$outroCanal->uuid);

        $titles = collect($response->json('data'))->pluck('title')->all();
        $this->assertEquals(['Do outro canal'], $titles);
    }

    public function test_filtro_de_canal_invalido_nao_retorna_nada(): void
    {
        Content::factory()->movie()->create(['canal_id' => $this->defaultCanal->id]);

        $response = $this->actingAs($this->admin)->getJson('/api/admin/contents?canal=uuid-invalido');

        $this->assertEmpty($response->json('data'));
    }

    public function test_admin_cria_filme_com_campos_minimos(): void
    {
        $response = $this->actingAs($this->admin)->postJson('/api/admin/contents', [
            'title' => 'Meu Filme',
            'type' => 'movie',
            'release_year' => 2025,
            'canal' => $this->defaultCanal->uuid,
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.title', 'Meu Filme')
            ->assertJsonPath('data.type', 'movie')
            ->assertJsonStructure(['data' => ['id', 'is_published', 'video_ref']]);

        $this->assertDatabaseHas('contents', ['title' => 'Meu Filme']);
    }

    public function test_admin_cria_conteudo_com_categorias(): void
    {
        $categoryA = Category::factory()->create();
        $categoryB = Category::factory()->create();

        $response = $this->actingAs($this->admin)->postJson('/api/admin/contents', [
            'title' => 'Filme com Categorias',
            'type' => 'movie',
            'release_year' => 2025,
            'category_ids' => [$categoryA->id, $categoryB->id],
            'canal' => $this->defaultCanal->uuid,
        ]);

        $response->assertStatus(201);
        $content = Content::withoutGlobalScope(PublishedScope::class)
            ->where('title', 'Filme com Categorias')->firstOrFail();

        $this->assertDatabaseHas('category_content', ['category_id' => $categoryA->id, 'content_id' => $content->id]);
        $this->assertDatabaseHas('category_content', ['category_id' => $categoryB->id, 'content_id' => $content->id]);
    }

    public function test_admin_atualiza_categorias_do_conteudo(): void
    {
        $categoryA = Category::factory()->create();
        $categoryB = Category::factory()->create();
        $content = Content::factory()->movie()->create();
        $content->categories()->attach($categoryA->id);

        $response = $this->actingAs($this->admin)->putJson("/api/admin/contents/{$content->uuid}", [
            'category_ids' => [$categoryB->id],
        ]);

        $response->assertStatus(200);
        $this->assertDatabaseMissing('category_content', ['category_id' => $categoryA->id, 'content_id' => $content->id]);
        $this->assertDatabaseHas('category_content', ['category_id' => $categoryB->id, 'content_id' => $content->id]);
    }

    public function test_admin_cria_conteudo_com_cast_e_director(): void
    {
        $response = $this->actingAs($this->admin)->postJson('/api/admin/contents', [
            'title' => 'Série Dramática',
            'type' => 'series',
            'release_year' => 2024,
            'cast' => ['Ator A', 'Ator B'],
            'director' => 'Diretor X',
            'canal' => $this->defaultCanal->uuid,
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.cast', ['Ator A', 'Ator B'])
            ->assertJsonPath('data.director', 'Diretor X');
    }

    public function test_admin_cria_filme_com_video_ref(): void
    {
        $response = $this->actingAs($this->admin)->postJson('/api/admin/contents', [
            'title' => 'Filme Teste',
            'type' => 'movie',
            'release_year' => 2025,
            'video_ref' => 'abc-123-guid',
            'canal' => $this->defaultCanal->uuid,
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.video_ref', 'abc-123-guid');
    }

    public function test_admin_atualiza_titulo(): void
    {
        $content = Content::factory()->movie()->create(['title' => 'Título Antigo']);

        $this->actingAs($this->admin)
            ->putJson("/api/admin/contents/{$content->uuid}", ['title' => 'Título Novo'])
            ->assertStatus(200)
            ->assertJsonPath('data.title', 'Título Novo');

        $this->assertDatabaseHas('contents', ['uuid' => $content->uuid, 'title' => 'Título Novo']);
    }

    public function test_admin_publica_conteudo(): void
    {
        $content = Content::withoutGlobalScope(PublishedScope::class)
            ->create(Content::factory()->movie()->make(['is_published' => false])->toArray());

        $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$content->uuid}/publish")
            ->assertStatus(200)
            ->assertJsonPath('data.is_published', true);

        $this->assertDatabaseHas('contents', ['uuid' => $content->uuid, 'is_published' => true]);
    }

    public function test_admin_despublica_conteudo(): void
    {
        $content = Content::factory()->movie()->create(['is_published' => true]);

        $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$content->uuid}/unpublish")
            ->assertStatus(200)
            ->assertJsonPath('data.is_published', false);
    }

    public function test_admin_soft_deleta_conteudo(): void
    {
        $content = Content::factory()->movie()->create();

        $this->actingAs($this->admin)
            ->deleteJson("/api/admin/contents/{$content->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.deleted', true);

        $this->assertSoftDeleted('contents', ['uuid' => $content->uuid]);
    }

    public function test_admin_restaura_conteudo_deletado(): void
    {
        $content = Content::factory()->movie()->create();
        $content->delete();

        $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$content->uuid}/restore")
            ->assertStatus(200);

        $this->assertDatabaseHas('contents', ['uuid' => $content->uuid, 'deleted_at' => null]);
    }

    public function test_listagem_filtra_por_status_published(): void
    {
        Content::factory()->movie()->create(['title' => 'Publicado', 'is_published' => true]);
        Content::withoutGlobalScope(PublishedScope::class)
            ->create(Content::factory()->movie()->make(['title' => 'Rascunho', 'is_published' => false])->toArray());

        $response = $this->actingAs($this->admin)
            ->getJson('/api/admin/contents?status=published');

        $titles = collect($response->json('data'))->pluck('title');
        $this->assertContains('Publicado', $titles->all());
        $this->assertNotContains('Rascunho', $titles->all());
    }

    public function test_listagem_filtra_por_busca_textual(): void
    {
        Content::factory()->movie()->create(['title' => 'Arquivo Delta']);
        Content::factory()->movie()->create(['title' => 'Jerusa Defende']);

        $response = $this->actingAs($this->admin)
            ->getJson('/api/admin/contents?search=Delta');

        $titles = collect($response->json('data'))->pluck('title');
        $this->assertContains('Arquivo Delta', $titles->all());
        $this->assertNotContains('Jerusa Defende', $titles->all());
    }

    public function test_conteudo_despublicado_nao_aparece_na_rota_publica(): void
    {
        $user = User::factory()->create();
        $content = Content::withoutGlobalScope(PublishedScope::class)
            ->create(Content::factory()->movie()->make(['is_published' => false])->toArray());

        $this->actingAs($user)
            ->getJson("/api/content/{$content->uuid}")
            ->assertStatus(404);
    }

    public function test_conteudo_publicado_aparece_na_rota_publica(): void
    {
        $user = User::factory()->create();
        $content = Content::factory()->movie()->create(['is_published' => true]);

        $this->actingAs($user)
            ->getJson("/api/content/{$content->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.id', $content->uuid);
    }

    public function test_short_nao_e_acessivel_via_endpoints_genericos_de_content(): void
    {
        $short = Content::factory()->create(['type' => 'short', 'video_ref' => 'guid-short']);

        $this->actingAs($this->admin)->getJson("/api/admin/contents/{$short->uuid}")->assertStatus(404);
        $this->actingAs($this->admin)->putJson("/api/admin/contents/{$short->uuid}", ['title' => 'x'])->assertStatus(404);
        $this->actingAs($this->admin)->deleteJson("/api/admin/contents/{$short->uuid}")->assertStatus(404);
        $this->actingAs($this->admin)->patchJson("/api/admin/contents/{$short->uuid}/publish")->assertStatus(404);

        // Também não aparece na listagem genérica
        $response = $this->actingAs($this->admin)->getJson('/api/admin/contents');
        $ids = collect($response->json('data'))->pluck('id');
        $this->assertNotContains($short->uuid, $ids);

        // Mas continua acessível pela rota própria de shorts
        $this->actingAs($this->admin)->getJson("/api/admin/shorts/{$short->uuid}")->assertStatus(200);
    }

    public function test_tipo_invalido_retorna_422(): void
    {
        $this->actingAs($this->admin)->postJson('/api/admin/contents', [
            'title' => 'Teste',
            'type' => 'curta-metragem',
            'release_year' => 2025,
        ])->assertStatus(422);
    }
}
