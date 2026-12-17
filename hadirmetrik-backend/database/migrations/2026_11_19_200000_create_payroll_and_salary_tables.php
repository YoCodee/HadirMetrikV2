<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations for payroll periods, frozen salary statements,
     * itemized components, and publication events.
     * References: docs/architecture.md §6.4.1, ADR 0012, PRD Phase 7.
     */
    public function up(): void
    {
        Schema::create('payroll_periods', function (Blueprint $table) {
            $table->id();
            $table->string('period', 7)->unique(); // YYYY-MM
            $table->date('starts_on');
            $table->date('ends_on');
            $table->date('pay_date');
            $table->string('status', 16)->default('draft'); // draft, reviewed, approved, published
            $table->foreignId('approved_by')->nullable()->constrained('users')->nullOnDelete();
            $table->foreignId('published_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestampTz('approved_at')->nullable();
            $table->timestampTz('published_at')->nullable();
            $table->timestampsTz();

            $table->index(['status', 'pay_date'], 'payroll_periods_status_pay_date_idx');
        });

        Schema::create('salary_statements', function (Blueprint $table) {
            $table->id();
            $table->foreignId('payroll_period_id')->constrained('payroll_periods')->restrictOnDelete();
            $table->foreignId('employee_id')->constrained('employees')->restrictOnDelete();
            $table->foreignId('employee_compensation_id')->nullable()->constrained('employee_compensations')->restrictOnDelete();
            $table->unsignedSmallInteger('version')->default(1);
            $table->foreignId('supersedes_statement_id')->nullable()->constrained('salary_statements')->restrictOnDelete();
            $table->string('currency', 3)->default('IDR');
            $table->decimal('total_earnings', 15, 2)->default(0);
            $table->decimal('total_deductions', 15, 2)->default(0);
            $table->decimal('net_salary', 15, 2)->default(0);
            $table->string('status', 16)->default('draft'); // draft, reviewed, published, superseded, cancelled
            $table->json('flags')->default('[]'); // ["late_deduction", "overtime_over_20h", "manual_adjustment"]
            $table->foreignId('reviewed_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestampTz('reviewed_at')->nullable();
            $table->timestampTz('published_at')->nullable();
            $table->timestampsTz();

            $table->index(['employee_id', 'payroll_period_id', 'status'], 'salary_statements_emp_period_status_idx');
            $table->index(['payroll_period_id', 'status'], 'salary_statements_period_status_idx');
        });

        Schema::create('salary_components', function (Blueprint $table) {
            $table->id();
            $table->foreignId('salary_statement_id')->constrained('salary_statements')->cascadeOnDelete();
            $table->string('kind', 16); // earning, deduction
            $table->string('code', 32); // base_salary, transport, meal, overtime, bonus, attendance_incentive, bpjs_kesehatan, bpjs_ketenagakerjaan, pph21, late_penalty, absence, manual_adjustment
            $table->string('label', 100);
            $table->text('explanation')->nullable();
            $table->decimal('quantity', 8, 2)->nullable();
            $table->decimal('rate', 15, 2)->nullable();
            $table->decimal('amount', 15, 2);
            $table->string('source', 16)->default('compensation'); // compensation, attendance, request, manual
            $table->string('source_ref', 64)->nullable();
            $table->unsignedSmallInteger('sort_order')->default(0);
            $table->timestampsTz();

            $table->index(['salary_statement_id', 'sort_order'], 'salary_components_statement_sort_idx');
        });

        Schema::create('salary_publication_events', function (Blueprint $table) {
            $table->id();
            $table->foreignId('payroll_period_id')->constrained('payroll_periods')->restrictOnDelete();
            $table->foreignId('salary_statement_id')->nullable()->constrained('salary_statements')->restrictOnDelete();
            $table->string('action', 32); // period.published, statement.published, statement.superseded
            $table->foreignId('actor_user_id')->constrained('users')->restrictOnDelete();
            $table->integer('statement_count')->nullable();
            $table->string('idempotency_key', 36)->nullable()->unique();
            $table->timestampTz('recorded_at')->useCurrent();

            $table->index('payroll_period_id');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('salary_publication_events');
        Schema::dropIfExists('salary_components');
        Schema::dropIfExists('salary_statements');
        Schema::dropIfExists('payroll_periods');
    }
};
