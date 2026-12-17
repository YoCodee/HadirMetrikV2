<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('clock_records', function (Blueprint $table) {
            $table->decimal('latitude', 9, 6)->nullable()->after('clock_out');
            $table->decimal('longitude', 9, 6)->nullable()->after('latitude');
            $table->decimal('accuracy_m', 8, 2)->nullable()->after('longitude');
            $table->integer('distance_m')->nullable()->after('accuracy_m');
            $table->boolean('inside_area')->nullable()->after('distance_m');
            $table->unsignedBigInteger('work_location_id')->nullable()->after('inside_area');
            $table->integer('late_minutes')->default(0)->after('work_location_id');
            $table->decimal('out_latitude', 9, 6)->nullable()->after('late_minutes');
            $table->decimal('out_longitude', 9, 6)->nullable()->after('out_latitude');
        });

        Schema::create('app_notifications', function (Blueprint $table) {
            $table->id();
            $table->unsignedBigInteger('user_id')->index();
            $table->string('category', 24); // absensi, tugas, surat, gaji, sistem
            $table->string('title', 255);
            $table->text('body')->nullable();
            $table->json('data')->nullable();
            $table->timestampTz('read_at')->nullable();
            $table->timestampsTz();
            $table->index(['user_id', 'read_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('app_notifications');
        Schema::table('clock_records', function (Blueprint $table) {
            $table->dropColumn([
                'latitude', 'longitude', 'accuracy_m', 'distance_m', 'inside_area',
                'work_location_id', 'late_minutes', 'out_latitude', 'out_longitude',
            ]);
        });
    }
};
