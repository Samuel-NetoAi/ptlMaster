<?php

namespace Tests\Feature\Api\Profiles;

use App\Models\User;
use App\Services\AccountDeletionService;
use App\Services\Auth\AccountProfiles;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AccountProfilesTest extends TestCase
{
    use RefreshDatabase;

    public function test_primary_profile_is_stable_and_preserves_existing_identity(): void
    {
        $user = User::factory()->create(['name' => 'Samuel', 'preferred_language' => 'en-US', 'default_quality' => '720p', 'autoplay_enabled' => false]);
        $this->actingAs($user);
        $first = $this->getJson('/api/user/profiles')->assertOk()->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.name', 'Samuel')->assertJsonPath('data.0.is_primary', true)
            ->assertJsonPath('data.0.default_quality', '720p')->assertJsonPath('data.0.autoplay_enabled', false);
        $this->getJson('/api/user/profiles')->assertOk()->assertJsonPath('data.0.id', $first->json('data.0.id'));
        $this->assertDatabaseCount('account_profiles', 1);
        $this->assertSame($user->email, $user->fresh()->email);
    }

    public function test_create_edit_and_remove_profile_do_not_create_or_change_an_account(): void
    {
        $user = User::factory()->create();
        $password = $user->getRawOriginal('password');
        $this->actingAs($user);
        $id = $this->postJson('/api/user/profiles', ['name' => 'Filha'])->assertCreated()
            ->assertJsonPath('data.is_primary', false)->json('data.id');
        $this->patchJson('/api/user/profiles/'.$id, ['name' => 'Maria', 'autoplay_enabled' => false])->assertOk()
            ->assertJsonPath('data.name', 'Maria')->assertJsonPath('data.autoplay_enabled', false);
        $this->getJson('/api/user/profiles')->assertOk()->assertJsonCount(2, 'data');
        $this->deleteJson('/api/user/profiles/'.$id)->assertOk();
        $this->getJson('/api/user/profiles')->assertOk()->assertJsonCount(1, 'data');
        $this->assertDatabaseCount('users', 1);
        $this->assertSame($password, $user->fresh()->getRawOriginal('password'));
        $this->assertAuthenticatedAs($user);
    }

    public function test_other_accounts_cannot_list_edit_or_remove_a_profile(): void
    {
        $owner = User::factory()->create();
        $other = User::factory()->create();
        $id = $this->actingAs($owner)->postJson('/api/user/profiles', ['name' => 'Privado'])->assertCreated()->json('data.id');
        $this->actingAs($other)->getJson('/api/user/profiles')->assertOk()->assertJsonCount(1, 'data');
        $this->patchJson('/api/user/profiles/'.$id, ['name' => 'Invadido'])->assertNotFound();
        $this->deleteJson('/api/user/profiles/'.$id)->assertNotFound();
        $this->assertDatabaseHas('account_profiles', ['uuid' => $id, 'name' => 'Privado', 'user_id' => $owner->id]);
    }

    public function test_primary_cannot_be_deleted_or_ownership_assigned_by_client(): void
    {
        $user = User::factory()->create();
        $other = User::factory()->create();
        $this->actingAs($user);
        $id = $this->getJson('/api/user/profiles')->json('data.0.id');
        $this->deleteJson('/api/user/profiles/'.$id)->assertStatus(409)->assertJsonPath('error.code', 'PRIMARY_PROFILE_REQUIRED');
        foreach (['user_id' => $other->id, 'primary_slot' => 1, 'email' => 'new@example.com', 'password' => 'something', 'is_primary' => true] as $key => $value) {
            $this->postJson('/api/user/profiles', ['name' => 'Nome', $key => $value])->assertUnprocessable();
            $this->patchJson('/api/user/profiles/'.$id, [$key => $value])->assertUnprocessable();
        }
        $this->assertDatabaseCount('account_profiles', 1);
    }

    public function test_profile_management_requires_authentication(): void
    {
        $this->getJson('/api/user/profiles')->assertUnauthorized();
        $this->postJson('/api/user/profiles', ['name' => 'Teste'])->assertUnauthorized();
        $this->patchJson('/api/user/profiles/missing', ['name' => 'Teste'])->assertUnauthorized();
        $this->deleteJson('/api/user/profiles/missing')->assertUnauthorized();
    }

    public function test_profiles_survive_logout_and_a_new_session_of_the_same_account(): void
    {
        $user = User::factory()->create();
        $token = $user->createToken('profile-test', ['access'])->plainTextToken;
        $this->withToken($token);
        $id = $this->postJson('/api/user/profiles', ['name' => 'Persistente'])->assertCreated()->json('data.id');
        $this->postJson('/api/auth/logout')->assertSuccessful();
        $this->assertDatabaseHas('account_profiles', ['uuid' => $id, 'user_id' => $user->id]);
        $this->app['auth']->forgetGuards();
        $user->withAccessToken(null);
        $newToken = $user->createToken('profile-test-new-session', ['access'])->plainTextToken;
        $response = $this->withToken($newToken)->getJson('/api/user/profiles')->assertOk()->assertJsonCount(2, 'data');
        $this->assertContains($id, array_column($response->json('data'), 'id'));
    }

    public function test_primary_creation_has_a_database_uniqueness_constraint(): void
    {
        $user = User::factory()->create();
        $service = app(AccountProfiles::class);
        $this->assertSame($service->primary($user)->id, $service->primary($user)->id);
        $this->expectException(UniqueConstraintViolationException::class);
        $duplicate = $service->primary($user)->replicate();
        $duplicate->save();
    }

    public function test_account_deletion_removes_profiles_but_not_another_account_profiles(): void
    {
        $user = User::factory()->create();
        $other = User::factory()->create();
        app(AccountProfiles::class)->primary($user);
        app(AccountProfiles::class)->primary($other);
        app(AccountDeletionService::class)->delete($user);
        $this->assertDatabaseMissing('account_profiles', ['user_id' => $user->id]);
        $this->assertDatabaseHas('account_profiles', ['user_id' => $other->id]);
    }
}
