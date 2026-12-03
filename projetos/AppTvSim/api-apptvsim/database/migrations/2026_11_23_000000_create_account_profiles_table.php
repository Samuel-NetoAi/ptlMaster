<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('account_profiles', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            // NULL for additional profiles; unique slot 1 for the primary.
            $table->unsignedTinyInteger('primary_slot')->nullable();
            $table->string('name', 120);
            $table->text('avatar_url')->nullable();
            $table->string('preferred_language', 10)->default('pt-BR');
            $table->string('default_quality', 10)->default('auto');
            $table->boolean('autoplay_enabled')->default(true);
            $table->timestamps();
            $table->unique(['user_id', 'primary_slot']);
        });

        $this->backfillExistingUsers();
    }

    public function backfillExistingUsers(): void
    {
        // Query builder deliberately avoids model hooks and future scopes.
        DB::table('users')->whereNull('account_deleted_at')->orderBy('id')->chunkById(200, function ($users) {
            foreach ($users as $user) {
                DB::table('account_profiles')->insertOrIgnore([
                    'uuid' => (string) Str::uuid(),
                    'user_id' => $user->id,
                    'primary_slot' => 1,
                    'name' => mb_substr($user->name ?: 'Principal', 0, 120),
                    'avatar_url' => $user->avatar_url,
                    'preferred_language' => $user->preferred_language ?: 'pt-BR',
                    'default_quality' => $user->default_quality ?: 'auto',
                    'autoplay_enabled' => $user->autoplay_enabled ?? true,
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);
            }
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('account_profiles');
    }
};
