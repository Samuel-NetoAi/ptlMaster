<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Content;
use App\Models\Episode;
use App\Models\Season;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class AdminEpisodeThumbnailTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    protected function setUp(): void
    {
        parent::setUp();
        $this->admin = User::factory()->admin()->create();
        Storage::fake('public');
    }

    public function test_upload_thumbnail_episodio_valido(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();
        $episode = Episode::factory()->for($season)->create();

        $file = UploadedFile::fake()->image('ep01.jpg', 640, 360);

        $response = $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/{$episode->uuid}/thumbnail", [
                'image' => $file,
            ]);

        $response->assertStatus(200)
            ->assertJsonStructure(['data' => ['thumbnail_url']]);

        $this->assertDatabaseMissing('episodes', [
            'uuid' => $episode->uuid, 'thumbnail_url' => null,
        ]);
    }

    public function test_upload_thumbnail_episodio_invalido_retorna_422(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();
        $episode = Episode::factory()->for($season)->create();

        $file = UploadedFile::fake()->create('roteiro.pdf', 200, 'application/pdf');

        $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/{$episode->uuid}/thumbnail", [
                'image' => $file,
            ])
            ->assertStatus(422);
    }

    public function test_upload_thumbnail_episodio_sem_arquivo_retorna_422(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();
        $episode = Episode::factory()->for($season)->create();

        $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/{$episode->uuid}/thumbnail", [])
            ->assertStatus(422);
    }
}
