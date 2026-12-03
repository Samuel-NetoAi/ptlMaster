<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->string('avatar_url')->nullable()->after('email');
            $table->string('preferred_language')->default('pt-BR')->after('avatar_url');
            $table->string('default_quality')->default('auto')->after('preferred_language');
            $table->boolean('autoplay_enabled')->default(true)->after('default_quality');
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn([
                'avatar_url',
                'preferred_language',
                'default_quality',
                'autoplay_enabled',
            ]);
        });
    }
};
