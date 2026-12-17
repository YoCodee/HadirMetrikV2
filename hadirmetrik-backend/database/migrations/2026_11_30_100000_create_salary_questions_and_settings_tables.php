<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('salary_questions')) {
            Schema::create('salary_questions', function (Blueprint $table) {
                $table->id();
                $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
                $table->unsignedBigInteger('salary_statement_id')->nullable();
                $table->string('period_label', 60)->nullable();
                $table->string('topic', 60)->default('Lainnya');
                $table->text('question');
                $table->text('answer')->nullable();
                $table->string('status', 20)->default('pending'); // pending, answered
                $table->unsignedBigInteger('answered_by')->nullable();
                $table->timestamp('answered_at')->nullable();
                $table->timestamps();
            });
        }

        if (! Schema::hasTable('organization_settings')) {
            Schema::create('organization_settings', function (Blueprint $table) {
                $table->id();
                $table->string('group', 40)->index();
                $table->string('key', 80)->unique();
                $table->text('value')->nullable();
                $table->unsignedBigInteger('updated_by')->nullable();
                $table->timestamps();
            });
        }

        if (! Schema::hasTable('holidays')) {
            Schema::create('holidays', function (Blueprint $table) {
                $table->id();
                $table->date('date')->unique();
                $table->string('name', 120);
                $table->string('type', 30)->default('national'); // national, company
                $table->timestamps();
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('holidays');
        Schema::dropIfExists('organization_settings');
        Schema::dropIfExists('salary_questions');
    }
};
