<?php

namespace Tests\Feature;

use App\Models\Canal;
use App\Models\Content;
use App\Support\CanalContext;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ContentShareTest extends TestCase
{
    use RefreshDatabase;

    public function test_public_link_and_landing_only_expose_metadata(): void
    {
        foreach (['movie', 'series'] as $type) {
            $content = Content::factory()->create(['type' => $type, 'title' => 'Conteúdo compartilhado', 'video_ref' => 'secret-stream-ref', 'canal_id' => $this->defaultCanal->id]);
            app(CanalContext::class)->clear();
            $path = "/c/{$this->defaultCanal->slug}/content/{$content->uuid}";
            $this->getJson("/api/share/content/{$content->uuid}")
                ->assertOk()->assertJsonPath('data.url', url($path))->assertDontSee('secret-stream-ref');
            $this->get($path)->assertOk()->assertSee('og:title', false)
                ->assertSee('Conteúdo compartilhado')->assertSee('com.tvsimbrasil.simplay')
                ->assertDontSee('secret-stream-ref')->assertDontSee('.m3u8');
        }
    }

    public function test_wrong_channel_and_wrong_content_type_are_not_shared(): void
    {
        $content = Content::factory()->create(['type' => 'movie']);
        $short = Content::factory()->create(['type' => 'short']);
        app(CanalContext::class)->clear();
        $this->get("/c/wrong/content/{$content->uuid}")->assertNotFound();
        $this->getJson("/api/share/content/{$short->uuid}")->assertNotFound();
    }

    public function test_unpublished_deleted_private_and_inactive_are_not_shared(): void
    {
        $draft = Content::factory()->create(['type' => 'series', 'is_published' => false]);
        $deleted = Content::factory()->create(['type' => 'movie']);
        $deleted->delete();
        $private = Canal::factory()->create(['visibility' => 'private']);
        $inactive = Canal::factory()->inactive()->create();
        $privateContent = Content::factory()->create(['type' => 'movie', 'canal_id' => $private->id]);
        $inactiveContent = Content::factory()->create(['type' => 'movie', 'canal_id' => $inactive->id]);
        app(CanalContext::class)->clear();
        foreach ([$draft, $deleted, $privateContent, $inactiveContent] as $content) {
            $this->getJson("/api/share/content/{$content->uuid}")->assertNotFound();
            $slug = $content->canal->slug;
            $this->get("/c/{$slug}/content/{$content->uuid}")->assertNotFound();
        }
    }

    public function test_html_metadata_is_escaped(): void
    {
        $content = Content::factory()->create(['type' => 'movie', 'title' => '<script>alert(1)</script>']);
        app(CanalContext::class)->clear();
        $this->get("/c/{$this->defaultCanal->slug}/content/{$content->uuid}")
            ->assertOk()->assertSee('&lt;script&gt;', false)->assertDontSee('<script>', false);
    }
}
