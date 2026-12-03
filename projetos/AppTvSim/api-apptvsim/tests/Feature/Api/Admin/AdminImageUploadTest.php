<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Content;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class AdminImageUploadTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    protected function setUp(): void
    {
        parent::setUp();
        $this->admin = User::factory()->admin()->create();
        Storage::fake('public');
    }

    public function test_upload_thumbnail_valido_atualiza_url(): void
    {
        $content = Content::factory()->movie()->create();
        $file = UploadedFile::fake()->image('poster.jpg', 400, 600);

        $response = $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$content->uuid}/thumbnail", [
                'image' => $file,
            ]);

        $response->assertStatus(200)
            ->assertJsonStructure(['data' => ['thumbnail_url']]);

        $url = $response->json('data.thumbnail_url');
        $this->assertNotNull($url);

        $this->assertDatabaseMissing('contents', [
            'uuid' => $content->uuid, 'thumbnail_url' => $content->thumbnail_url,
        ]);
    }

    public function test_upload_banner_valido_atualiza_url(): void
    {
        $content = Content::factory()->movie()->create();
        $file = UploadedFile::fake()->image('banner.png', 1920, 1080);

        $response = $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$content->uuid}/banner", [
                'image' => $file,
            ]);

        $response->assertStatus(200)
            ->assertJsonStructure(['data' => ['banner_url']]);
    }

    public function test_upload_arquivo_invalido_retorna_422(): void
    {
        $content = Content::factory()->movie()->create();
        $file = UploadedFile::fake()->create('documento.pdf', 500, 'application/pdf');

        $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$content->uuid}/thumbnail", [
                'image' => $file,
            ])
            ->assertStatus(422);
    }

    public function test_upload_acima_de_5mb_retorna_422(): void
    {
        $content = Content::factory()->movie()->create();
        $file = UploadedFile::fake()->image('grande.jpg')->size(6000);

        $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$content->uuid}/thumbnail", [
                'image' => $file,
            ])
            ->assertStatus(422);
    }

    public function test_upload_sem_arquivo_retorna_422(): void
    {
        $content = Content::factory()->movie()->create();

        $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$content->uuid}/thumbnail", [])
            ->assertStatus(422);
    }
}
