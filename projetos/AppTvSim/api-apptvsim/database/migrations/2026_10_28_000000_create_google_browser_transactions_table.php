<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('google_browser_transactions', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->string('challenge', 43);
            $table->string('device_name', 60);
            $table->string('ticket_hash', 64)->nullable()->unique();
            $table->string('state_hash', 64)->nullable()->unique();
            $table->string('nonce_hash', 64)->nullable();
            $table->string('status', 24)->default('created');
            $table->string('error_code', 48)->nullable();
            $table->text('identity')->nullable();
            $table->string('link_code_hash')->nullable();
            $table->timestamp('link_code_sent_at')->nullable();
            $table->unsignedTinyInteger('link_attempts')->default(0);
            $table->timestamp('expires_at')->index();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('google_browser_transactions');
    }
};
