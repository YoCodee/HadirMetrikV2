<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('clock_records', function (Blueprint $table) {
            $table->decimal('face_score', 5, 2)->nullable()->after('late_minutes');
            $table->string('face_photo_path')->nullable()->after('face_score');
        });
    }

    public function down(): void
    {
        Schema::table('clock_records', function (Blueprint $table) {
            $table->dropColumn(['face_score', 'face_photo_path']);
        });
    }
};
