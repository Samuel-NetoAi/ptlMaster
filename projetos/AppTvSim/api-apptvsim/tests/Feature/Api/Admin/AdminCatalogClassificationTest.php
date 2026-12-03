<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\Category;
use App\Models\Content;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminCatalogClassificationTest extends TestCase
{
    use RefreshDatabase;

    public function test_carousel_members_can_be_ordered_and_cleared_without_touching_other_categories(): void
    {
        $admin = User::factory()->admin()->create();
        $category = Category::factory()->create();
        $other = Category::factory()->create();
        $first = Content::factory()->movie()->create(['is_published' => true]);
        $draft = Content::factory()->movie()->create(['is_published' => false]);
        $other->contents()->attach($first->id);
        $payload = ['name' => 'Curadoria', 'display_order' => 1, 'is_active' => true,
            'content_uuids' => [$draft->uuid, $first->uuid]];
        $this->actingAs($admin)->putJson('/api/admin/categories/'.$category->uuid, $payload)
            ->assertOk()->assertJsonPath('data.contents.0.id', $draft->uuid)
            ->assertJsonPath('data.contents.0.is_published', false)
            ->assertJsonPath('data.contents.1.id', $first->uuid);
        $this->getJson('/api/admin/categories?canal='.$this->defaultCanal->uuid)
            ->assertOk()->assertJsonPath('data.0.contents.0.id', $draft->uuid);
        // Omitir seleção preserva; lista vazia remove apenas desta categoria.
        unset($payload['content_uuids']);
        $this->putJson('/api/admin/categories/'.$category->uuid, $payload)
            ->assertOk()->assertJsonCount(2, 'data.contents');
        $payload['content_uuids'] = [];
        $this->putJson('/api/admin/categories/'.$category->uuid, $payload)
            ->assertOk()->assertJsonCount(0, 'data.contents');
        $this->assertDatabaseHas('category_content', ['category_id' => $other->id, 'content_id' => $first->id]);
        $this->assertFalse($draft->fresh()->is_published);
    }

    public function test_carousel_rejects_foreign_deleted_short_and_duplicate_members_atomically(): void
    {
        $admin = User::factory()->admin()->create();
        $category = Category::factory()->create(['name' => 'Original']);
        $valid = Content::factory()->movie()->create();
        $foreign = Content::factory()->movie()->create(['canal_id' => Canal::factory()->create()->id]);
        $short = Content::factory()->create(['type' => 'short']);
        $deleted = Content::factory()->movie()->create();
        $deleted->delete();
        $category->contents()->attach($valid->id);
        foreach ([[$foreign->uuid], [$short->uuid], [$deleted->uuid], [$valid->uuid, $valid->uuid]] as $uuids) {
            $this->actingAs($admin)->putJson('/api/admin/categories/'.$category->uuid, [
                'name' => 'Não salvar', 'display_order' => 1, 'is_active' => true, 'content_uuids' => $uuids,
            ])->assertUnprocessable();
            $this->assertSame('Original', $category->fresh()->name);
            $this->assertDatabaseHas('category_content', ['category_id' => $category->id, 'content_id' => $valid->id]);
        }
    }

    public function test_multiple_categories_survive_edit_and_can_be_cleared(): void
    {
        $admin = User::factory()->admin()->create();
        $ids = Category::factory()->count(2)->create()->pluck('id')->all();
        $response = $this->actingAs($admin)->postJson('/api/admin/contents', [
            'canal' => $this->defaultCanal->uuid, 'title' => 'Filme', 'type' => 'movie',
            'release_year' => 2026, 'genres' => ['Ação', 'Suspense'], 'category_ids' => $ids,
        ])->assertCreated()->assertJsonPath('data.category_ids', $ids);
        $uuid = $response->json('data.id');
        $this->putJson("/api/admin/contents/{$uuid}", ['title' => 'Novo nome'])
            ->assertOk()->assertJsonPath('data.category_ids', $ids);
        $this->putJson("/api/admin/contents/{$uuid}", ['category_ids' => []])
            ->assertOk()->assertJsonPath('data.category_ids', [])
            ->assertJsonPath('data.type', 'movie')->assertJsonPath('data.genres', ['Ação', 'Suspense']);
    }

    public function test_cross_channel_category_is_rejected_before_any_write(): void
    {
        $admin = User::factory()->admin()->create();
        $other = Canal::factory()->create();
        $category = Category::factory()->create(['canal_id' => $other->id]);
        $content = Content::factory()->movie()->create();
        $this->actingAs($admin)->putJson("/api/admin/contents/{$content->uuid}", [
            'title' => 'Não deve salvar', 'category_ids' => [$category->id],
        ])->assertUnprocessable();
        $this->assertNotSame('Não deve salvar', $content->fresh()->title);
        $this->postJson('/api/admin/contents', [
            'canal' => $this->defaultCanal->uuid, 'title' => 'Inválido', 'type' => 'movie',
            'release_year' => 2026, 'category_ids' => [$category->id],
        ])->assertUnprocessable();
    }

    public function test_category_can_be_renamed_reordered_and_hidden_without_changing_slug(): void
    {
        $admin = User::factory()->admin()->create();
        $response = $this->actingAs($admin)->postJson('/api/admin/categories', [
            'canal' => $this->defaultCanal->uuid, 'name' => 'Seleção especial',
            'display_order' => 20, 'is_active' => true,
        ])->assertCreated();
        $category = $response->json('data');
        $this->getJson('/api/admin/categories?canal='.$this->defaultCanal->uuid)
            ->assertOk()->assertJsonPath('data.0.uuid', $category['uuid']);
        $this->putJson('/api/admin/categories/'.$category['uuid'], [
            'name' => 'Nova seleção', 'display_order' => 1, 'is_active' => false,
        ])->assertOk()->assertJsonPath('data.slug', $category['slug'])
            ->assertJsonPath('data.display_order', 1)->assertJsonPath('data.is_active', false);
        $this->getJson('/api/catalog')->assertOk()->assertJsonCount(0, 'data')
            ->assertJsonPath('meta.hidden_categories.0.name', 'Nova seleção');
    }

    public function test_category_names_may_repeat_between_channels(): void
    {
        $admin = User::factory()->admin()->create();
        foreach ([$this->defaultCanal, Canal::factory()->create()] as $canal) {
            $this->actingAs($admin)->postJson('/api/admin/categories', [
                'canal' => $canal->uuid, 'name' => 'Ação', 'display_order' => 0, 'is_active' => true,
            ])->assertCreated();
        }
    }

    public function test_home_role_is_explicit_survives_rename_and_is_in_catalog(): void
    {
        $admin = User::factory()->admin()->create();
        $response = $this->actingAs($admin)->postJson('/api/admin/categories', [
            'canal' => $this->defaultCanal->uuid, 'name' => 'Seleção principal',
            'display_order' => 0, 'is_active' => true, 'home_role' => 'hero',
        ])->assertCreated()->assertJsonPath('data.home_role', 'hero');
        $uuid = $response->json('data.uuid');
        $this->putJson('/api/admin/categories/'.$uuid, [
            'name' => 'Outro nome', 'display_order' => 0, 'is_active' => true,
        ])->assertOk()->assertJsonPath('data.home_role', 'hero');
        $this->getJson('/api/catalog')->assertOk()->assertJsonPath('data.0.category.home_role', 'hero');
        $this->putJson('/api/admin/categories/'.$uuid, [
            'name' => 'Outro nome', 'display_order' => 0, 'is_active' => true, 'home_role' => 'invalid',
        ])->assertUnprocessable();
    }

    public function test_type_pagination_does_not_omit_titles_with_equal_sort_fields(): void
    {
        $user = User::factory()->create();
        Content::factory()->movie()->count(65)->create(['title' => 'Mesmo nome', 'release_year' => 2026, 'is_premium' => false]);
        $first = $this->actingAs($user)->getJson('/api/catalog?type=movie&paginate=1&limit=50')
            ->assertOk()->assertJsonCount(50, 'data')->assertJsonPath('meta.has_more', true);
        $second = $this->getJson('/api/catalog?type=movie&paginate=1&limit=50&cursor='.urlencode($first->json('meta.next_cursor')))
            ->assertOk()->assertJsonCount(15, 'data')->assertJsonPath('meta.has_more', false);
        $ids = array_merge(array_column($first->json('data'), 'id'), array_column($second->json('data'), 'id'));
        $this->assertCount(65, array_unique($ids));
    }

    public function test_permissions_protect_other_channels_and_read_only_admin(): void
    {
        $category = Category::factory()->create();
        $editor = User::factory()->editor()->create();
        $this->actingAs($editor)->getJson('/api/admin/categories?canal='.$this->defaultCanal->uuid)->assertNotFound();
        $this->putJson('/api/admin/categories/'.$category->uuid, [
            'name' => 'Inválido', 'display_order' => 0, 'is_active' => true,
        ])->assertForbidden();
        $viewer = User::factory()->viewer()->create();
        $this->actingAs($viewer)->postJson('/api/admin/categories', [])->assertForbidden();
    }

    public function test_editorial_carousels_overlap_keep_order_and_exclude_shorts(): void
    {
        $user = User::factory()->create();
        $first = Category::factory()->create(['display_order' => 1]);
        $second = Category::factory()->create(['display_order' => 2]);
        $movie = Content::factory()->movie()->create(['genres' => ['Ação', 'Suspense']]);
        $short = Content::factory()->create(['type' => 'short']);
        $first->contents()->attach([$movie->id, $short->id]);
        $second->contents()->attach($movie->id);
        $this->actingAs($user)->getJson('/api/catalog')->assertOk()
            ->assertJsonPath('data.0.items.0.id', $movie->uuid)
            ->assertJsonPath('data.1.items.0.id', $movie->uuid)
            ->assertJsonPath('data.0.total', 1)->assertJsonCount(1, 'data.0.items');
        $this->getJson('/api/catalog/category/'.$first->slug)->assertOk()->assertJsonCount(1, 'data');
    }
}
