<?php

namespace Tests\Feature\Api\Profiles;

use Illuminate\Foundation\Testing\RefreshDatabaseState;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;
use Tests\TestCase;

/** Exercises the actual up() migrations over populated pre-profile tables. */
class OttUpgradeTest extends TestCase
{
    public function test_upgrade_preserves_accounts_catalog_and_legacy_progress_and_supports_both_clients(): void
    {
        // Only the disposable PHPUnit connection is permitted, never the local LAB DB.
        $this->assertSame('testing', app()->environment());
        $this->assertSame('sqlite', config('database.default'));
        $this->assertSame(':memory:', config('database.connections.sqlite.database'));
        Schema::dropAllTables();
        RefreshDatabaseState::$migrated = false;
        $this->beforeApplicationDestroyed(function () {
            Schema::dropAllTables();
            RefreshDatabaseState::$migrated = false;
        });
        $paths = array_values(array_filter(glob(database_path('migrations/*.php')), fn ($path) => basename($path) < '2026_11_23_000000'));
        $this->artisan('migrate', ['--path' => $paths, '--realpath' => true, '--force' => true])->assertExitCode(0);
        $this->assertFalse(Schema::hasTable('account_profiles'));
        $this->assertFalse(Schema::hasColumn('watch_progress', 'revision'));
        $canal = DB::table('canais')->where('slug', 'tv-sim-brasil')->first();
        $headers = ['X-Canal' => $canal->uuid];
        $ids = [];
        foreach (['a', 'b'] as $name) {
            $ids[$name] = DB::table('users')->insertGetId([
                'uuid' => (string) Str::uuid(), 'name' => 'Conta '.$name,
                'email' => $name.'@upgrade.test', 'password' => Hash::make('Upgrade-test-123'),
                'default_quality' => '720p', 'created_at' => now(), 'updated_at' => now(),
            ]);
        }
        $uuid = (string) Str::uuid();
        $content = DB::table('contents')->insertGetId([
            'uuid' => $uuid, 'canal_id' => $canal->id, 'title' => 'Acervo anterior à atualização',
            'type' => 'movie', 'release_year' => 2026, 'is_published' => true,
            'published_at' => now(), 'thumbnail_url' => 'https://images.example.test/cover.jpg',
            'created_at' => now(), 'updated_at' => now(),
        ]);
        foreach ($ids as $name => $id) {
            DB::table('watch_progress')->insert([
                'user_id' => $id, 'content_id' => $content, 'canal_id' => $canal->id,
                'position_seconds' => $name === 'a' ? 120 : 300, 'completed' => false,
                'duration_seconds' => 600, 'created_at' => now(), 'updated_at' => now(),
            ]);
            DB::table('watchlist_items')->insert([
                'uuid' => (string) Str::uuid(), 'user_id' => $id, 'content_id' => $uuid,
                'canal_id' => $canal->id, 'created_at' => now(), 'updated_at' => now(),
            ]);
        }
        $usersBefore = DB::table('users')->orderBy('id')->get()->toJson();
        $contentsBefore = DB::table('contents')->orderBy('id')->get()->toJson();
        $this->artisan('migrate', ['--force' => true])->assertExitCode(0);
        $this->assertSame($usersBefore, DB::table('users')->orderBy('id')->get()->toJson());
        $this->assertSame($contentsBefore, DB::table('contents')->orderBy('id')->get()->toJson());
        $this->assertSame(2, DB::table('account_profiles')->count());
        foreach ($ids as $name => $id) {
            $primary = DB::table('account_profiles')->where('user_id', $id)->where('primary_slot', 1)->first();
            $row = DB::table('watch_progress')->where('user_id', $id)->first();
            $this->assertSame($primary->id, $row->profile_id);
            $this->assertSame($name === 'a' ? 120 : 300, $row->position_seconds);
            $this->assertSame(0, $row->revision);
            $this->assertSame($primary->id, DB::table('watchlist_items')->where('user_id', $id)->value('profile_id'));
        }
        // Re-running migrate is a no-op and cannot duplicate principal profiles.
        $this->artisan('migrate', ['--force' => true])->assertExitCode(0);
        $this->assertSame(2, DB::table('account_profiles')->count());
        $login = $this->postJson('/api/auth/login', ['email' => 'a@upgrade.test', 'password' => 'Upgrade-test-123', 'device_name' => 'upgrade-legacy'])->assertOk();
        $headers['Authorization'] = 'Bearer '.$login->json('data.access_token');
        $primary = $this->getJson('/api/user/profiles', $headers)->assertOk()->json('data.0.id');
        // Old client without X-Profile continues on its own principal profile.
        $this->getJson('/api/progress/'.$uuid, $headers)->assertOk()->assertJsonPath('data.progress.position_seconds', 120);
        config(['progress.require_revision' => false]);
        $this->putJson('/api/progress/'.$uuid, ['position_seconds' => 125, 'completed' => false], $headers)->assertOk()->assertJsonPath('data.progress.revision', 1);
        // OTT with revision can coexist; its stale operation is rejected after another write.
        $headers['X-Profile'] = $primary;
        $operation = ['position_seconds' => 140, 'completed' => false, 'base_revision' => 1, 'operation_id' => (string) Str::uuid()];
        $this->putJson('/api/progress/'.$uuid, $operation, $headers)->assertOk()->assertJsonPath('data.progress.revision', 2);
        $this->putJson('/api/progress/'.$uuid, $operation, $headers)->assertOk()->assertJsonPath('data.progress.revision', 2);
        $this->putJson('/api/progress/'.$uuid, ['position_seconds' => 180, 'completed' => false], $headers)->assertOk();
        $this->putJson('/api/progress/'.$uuid, $operation, $headers)->assertStatus(409)->assertJsonPath('data.progress.position_seconds', 180);
        $other = $this->postJson('/api/user/profiles', ['name' => 'Segundo'], $headers)->assertCreated()->json('data.id');
        $this->getJson('/api/progress/'.$uuid, [...$headers, 'X-Profile' => $other])->assertOk()->assertJsonPath('data.progress.position_seconds', 0);
        $this->assertSame(300, DB::table('watch_progress')->where('user_id', $ids['b'])->value('position_seconds'));
        config(['progress.require_revision' => true]);
        $this->putJson('/api/progress/'.$uuid, ['position_seconds' => 190, 'completed' => false], $headers)->assertStatus(428);
    }
}
