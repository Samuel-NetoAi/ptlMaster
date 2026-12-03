<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->enum('admin_role', ['super_admin', 'editor', 'viewer'])
                ->nullable()
                ->after('is_admin');
            $table->boolean('is_banned')->default(false)->after('admin_role');
            $table->timestamp('banned_at')->nullable()->after('is_banned');
            $table->string('banned_reason')->nullable()->after('banned_at');
        });

        // Usuários que já eram is_admin=true promovidos a super_admin
        DB::table('users')
            ->where('is_admin', true)
            ->update(['admin_role' => 'super_admin']);
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn(['admin_role', 'is_banned', 'banned_at', 'banned_reason']);
        });
    }
};
