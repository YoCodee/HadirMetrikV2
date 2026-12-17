<?php

namespace Tests\Feature\Api\V1\Hr;

use App\Modules\Payroll\Infrastructure\Models\PayrollPeriod;
use App\Modules\Payroll\Infrastructure\Models\SalaryStatement;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\Support\CreatesEmployeeData;
use Tests\TestCase;

class PayrollPeriodTest extends TestCase
{
    use CreatesEmployeeData;
    use RefreshDatabase;

    public function test_hr_can_create_and_generate_payroll_period(): void
    {
        $hrUser = $this->makeHrUser();
        $employee = $this->makeEmployeeRecord();

        // 1. Create period
        $createResponse = $this->actingAs($hrUser, 'sanctum')->postJson('/api/v1/hr/payroll-periods', [
            'period' => '2026-10',
            'starts_on' => '2026-10-01',
            'ends_on' => '2026-10-31',
            'pay_date' => '2026-10-25',
        ]);

        $createResponse->assertCreated()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.period.period', '2026-10')
            ->assertJsonPath('data.period.status', 'draft');

        $periodId = $createResponse->json('data.period.id');

        // 2. Generate statements
        $generateResponse = $this->actingAs($hrUser, 'sanctum')->postJson("/api/v1/hr/payroll-periods/{$periodId}/generate");

        $generateResponse->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.statement_count', 1);

        $this->assertDatabaseHas('salary_statements', [
            'payroll_period_id' => $periodId,
            'employee_id' => $employee->id,
            'status' => 'draft',
        ]);
    }

    public function test_hr_workflow_review_approve_and_publish(): void
    {
        $hrUser = $this->makeHrUser();
        $employee = $this->makeEmployeeRecord();

        $period = PayrollPeriod::create([
            'period' => '2026-10',
            'starts_on' => '2026-10-01',
            'ends_on' => '2026-10-31',
            'pay_date' => '2026-10-25',
            'status' => 'draft',
        ]);

        $statement = SalaryStatement::create([
            'payroll_period_id' => $period->id,
            'employee_id' => $employee->id,
            'currency' => 'IDR',
            'total_earnings' => 6410000.0,
            'total_deductions' => 347500.0,
            'net_salary' => 6062500.0,
            'status' => 'draft',
        ]);

        // 1. Approve fails when unreviewed
        $approveFail = $this->actingAs($hrUser, 'sanctum')->postJson("/api/v1/hr/payroll-periods/{$period->id}/approve");
        $approveFail->assertStatus(409)
            ->assertJsonPath('errors.code.0', 'PERIOD_NOT_READY');

        // 2. Review statement
        $reviewResponse = $this->actingAs($hrUser, 'sanctum')->postJson("/api/v1/hr/salary-statements/{$statement->id}/review");
        $reviewResponse->assertOk()
            ->assertJsonPath('data.statement.status', 'reviewed');

        // 3. Approve succeeds
        $approveSuccess = $this->actingAs($hrUser, 'sanctum')->postJson("/api/v1/hr/payroll-periods/{$period->id}/approve");
        $approveSuccess->assertOk()
            ->assertJsonPath('data.period.status', 'approved');

        // 4. Publish with Idempotency-Key
        $idempotencyKey = (string) Str::uuid();
        $publishResponse = $this->actingAs($hrUser, 'sanctum')
            ->withHeader('Idempotency-Key', $idempotencyKey)
            ->postJson("/api/v1/hr/payroll-periods/{$period->id}/publish");

        $publishResponse->assertOk()
            ->assertJsonPath('data.status', 'published')
            ->assertJsonPath('data.statement_count', 1);

        $this->assertDatabaseHas('salary_statements', [
            'id' => $statement->id,
            'status' => 'published',
        ]);

        $this->assertDatabaseHas('salary_publication_events', [
            'payroll_period_id' => $period->id,
            'action' => 'period.published',
            'idempotency_key' => $idempotencyKey,
        ]);

        // 5. Replay with same Idempotency-Key returns same result
        $replayResponse = $this->actingAs($hrUser, 'sanctum')
            ->withHeader('Idempotency-Key', $idempotencyKey)
            ->postJson("/api/v1/hr/payroll-periods/{$period->id}/publish");

        $replayResponse->assertOk()
            ->assertJsonPath('data.status', 'published')
            ->assertJsonPath('data.statement_count', 1);
    }
}
