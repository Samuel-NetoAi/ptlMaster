<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->json('participants')->nullable();
            $table->json('producers')->nullable();
            $table->string('production_company')->nullable();
            $table->json('rating_descriptors')->nullable();
            $table->text('rating_reason')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->dropColumn([
                'participants', 'producers', 'production_company',
                'rating_descriptors', 'rating_reason',
            ]);
        });
    }
};
