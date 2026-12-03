<?php

namespace Tests\Feature\Api\Profiles;

use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Foundation\Testing\RefreshDatabaseState;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class AccountProfilesMigrationTest extends TestCase
{
    use DatabaseMigrations;

    public function runDatabaseMigrations(): void
    {
        $this->refreshTestDatabase();
        // This test exercises only the new migration up/down. Cleaning the
        // disposable schema must not roll back unrelated historical migrations.
        $this->beforeApplicationDestroyed(function () {
            Schema::dropAllTables();
            RefreshDatabaseState::$migrated = false;
        });
    }

    public function test_migration_backfills_active_users_without_changing_accounts(): void
    {
        $user = User::factory()->create(['name' => 'Conta existente', 'default_quality' => '480p']);
        $deleted = User::factory()->create(['account_deleted_at' => now()]);
        $originalAccount = $user->fresh()->getAttributes();
        $migration = require database_path('migrations/2026_11_23_000000_create_account_profiles_table.php');
        $migration->backfillExistingUsers();
        $migration->backfillExistingUsers();
        $this->assertDatabaseHas('account_profiles', ['user_id' => $user->id, 'name' => 'Conta existente', 'primary_slot' => 1, 'default_quality' => '480p']);
        $this->assertDatabaseMissing('account_profiles', ['user_id' => $deleted->id]);
        $this->assertSame($user->email, $user->fresh()->email);
        $this->assertTrue($originalAccount === $user->fresh()->getAttributes(), 'Account fields must remain unchanged.');
        $this->assertSame(1, DB::table('account_profiles')->where('user_id', $user->id)->count());
        $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'password', // Default password of the isolated test factory.
        ])->assertOk()->assertJsonPath('data.user.id', $user->uuid);
        $this->assertTrue(Schema::hasTable('watch_progress'));
        $this->assertSame(2, DB::table('users')->count());
    }
}
