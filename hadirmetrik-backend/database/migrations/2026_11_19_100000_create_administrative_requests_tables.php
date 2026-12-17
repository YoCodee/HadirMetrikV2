<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations for administrative requests (cuti, izin, lembur),
     * two-step approvals (supervisor -> HR), and supporting attachments.
     * References: docs/architecture.md §6.4, PRD K8, H4.
     */
    public function up(): void
    {
        Schema::create('administrative_requests', function (Blueprint $table) {
            $table->id();
            $table->foreignId('employee_id')->constrained('employees')->restrictOnDelete();
            $table->string('request_type', 16); // cuti, izin, lembur
            $table->string('category', 24)->nullable(); // tahunan, khusus, pribadi, sakit, dinas_luar
            $table->string('special_reason', 24)->nullable(); // menikah, duka, melahirkan
            $table->date('start_date');
            $table->date('end_date');
            $table->string('day_portion', 16)->default('full'); // full, morning, afternoon
            $table->decimal('day_count', 4, 1)->nullable();
            $table->date('overtime_date')->nullable();
            $table->decimal('overtime_hours', 4, 2)->nullable();
            $table->text('reason');
            $table->string('status', 16)->default('submitted'); // submitted, under_review, approved, rejected, needs_revision, cancelled
            $table->timestampTz('submitted_at')->useCurrent();
            $table->timestampTz('decided_at')->nullable();
            $table->timestampTz('cancelled_at')->nullable();
            $table->timestampsTz();

            $table->index(['employee_id', 'request_type', 'start_date'], 'admin_req_emp_type_date_idx');
            $table->index(['status', 'submitted_at'], 'admin_req_status_submitted_idx');
        });

        Schema::create('request_approvals', function (Blueprint $table) {
            $table->id();
            $table->foreignId('administrative_request_id')->constrained('administrative_requests')->cascadeOnDelete();
            $table->unsignedSmallInteger('round')->default(1);
            $table->unsignedSmallInteger('step_order'); // 1 = atasan, 2 = HR
            $table->string('approver_role', 16); // supervisor, hr
            $table->foreignId('approver_user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('status', 16)->default('pending'); // pending, approved, rejected, needs_revision, skipped
            $table->text('note')->nullable(); // Wajib minimal 20 karakter jika rejected
            $table->timestampTz('decided_at')->nullable();
            $table->timestampsTz();

            $table->unique(['administrative_request_id', 'round', 'step_order'], 'req_approvals_req_round_step_unique');
            $table->index(['approver_user_id', 'status'], 'req_approvals_user_status_idx');
        });

        Schema::create('request_attachments', function (Blueprint $table) {
            $table->id();
            $table->foreignId('administrative_request_id')->constrained('administrative_requests')->cascadeOnDelete();
            $table->string('kind', 24); // doctor_note, assignment_letter, other
            $table->string('storage_disk', 32)->default('local');
            $table->string('object_key', 512)->unique();
            $table->string('original_name', 255);
            $table->string('mime_type', 100);
            $table->unsignedBigInteger('size_bytes');
            $table->string('sha256', 64);
            $table->foreignId('uploaded_by')->constrained('users')->restrictOnDelete();
            $table->timestampsTz();

            $table->index('administrative_request_id');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('request_attachments');
        Schema::dropIfExists('request_approvals');
        Schema::dropIfExists('administrative_requests');
    }
};
