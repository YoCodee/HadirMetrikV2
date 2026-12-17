<?php

namespace Tests\Feature\Api\V1\App;

use App\Modules\Payroll\Infrastructure\Models\PayrollPeriod;
use App\Modules\Payroll\Infrastructure\Models\SalaryComponent;
use App\Modules\Payroll\Infrastructure\Models\SalaryStatement;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Support\CreatesEmployeeData;
use Tests\TestCase;

class SalaryStatementTest extends TestCase
{
    use CreatesEmployeeData;
    use RefreshDatabase;

    private function makePeriod(array $attributes = []): PayrollPeriod
    {
        return PayrollPeriod::create(array_merge([
            'period' => '2026-10',
            'starts_on' => '2026-10-01',
            'ends_on' => '2026-10-31',
            'pay_date' => '2026-10-25',
            'status' => PayrollPeriod::STATUS_PUBLISHED,
        ], $attributes));
    }

    private function makeStatement(array $attributes = []): SalaryStatement
    {
        $statement = SalaryStatement::create(array_merge([
            'payroll_period_id' => $this->makePeriod()->id,
            'employee_id' => $this->makeEmployeeRecord()->id,
            'currency' => 'IDR',
            'total_earnings' => 6410000.0,
            'total_deductions' => 347500.0,
            'net_salary' => 6062500.0,
            'status' => SalaryStatement::STATUS_PUBLISHED,
            'flags' => [],
        ], $attributes));

        // Earnings
        SalaryComponent::create([
            'salary_statement_id' => $statement->id,
            'kind' => SalaryComponent::KIND_EARNING,
            'code' => SalaryComponent::CODE_BASE_SALARY,
            'label' => 'Gaji Pokok',
            'explanation' => 'Sesuai kontrak',
            'amount' => 5200000.0,
            'source' => 'compensation',
            'sort_order' => 1,
        ]);
        SalaryComponent::create([
            'salary_statement_id' => $statement->id,
            'kind' => SalaryComponent::KIND_EARNING,
            'code' => SalaryComponent::CODE_TRANSPORT,
            'label' => 'Tunjangan Transport',
            'amount' => 550000.0,
            'source' => 'compensation',
            'sort_order' => 2,
        ]);
        SalaryComponent::create([
            'salary_statement_id' => $statement->id,
            'kind' => SalaryComponent::KIND_EARNING,
            'code' => SalaryComponent::CODE_MEAL,
            'label' => 'Tunjangan Makan',
            'amount' => 660000.0,
            'source' => 'compensation',
            'sort_order' => 3,
        ]);

        // Deductions
        SalaryComponent::create([
            'salary_statement_id' => $statement->id,
            'kind' => SalaryComponent::KIND_DEDUCTION,
            'code' => SalaryComponent::CODE_BPJS_KESEHATAN,
            'label' => 'BPJS Kesehatan',
            'amount' => 52000.0,
            'source' => 'compensation',
            'sort_order' => 10,
        ]);
        SalaryComponent::create([
            'salary_statement_id' => $statement->id,
            'kind' => SalaryComponent::KIND_DEDUCTION,
            'code' => SalaryComponent::CODE_BPJS_KETENAGAKERJAAN,
            'label' => 'BPJS Ketenagakerjaan',
            'amount' => 156000.0,
            'source' => 'compensation',
            'sort_order' => 11,
        ]);
        SalaryComponent::create([
            'salary_statement_id' => $statement->id,
            'kind' => SalaryComponent::KIND_DEDUCTION,
            'code' => SalaryComponent::CODE_PPH21,
            'label' => 'PPh 21',
            'amount' => 139500.0,
            'source' => 'compensation',
            'sort_order' => 12,
        ]);

        return $statement;
    }

    public function test_employee_cannot_see_draft_statements(): void
    {
        $user = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord(['user_id' => $user->id]);

        $this->makeStatement([
            'employee_id' => $employee->id,
            'status' => SalaryStatement::STATUS_DRAFT,
        ]);

        $response = $this->actingAs($user, 'sanctum')->getJson('/api/v1/salary-statements');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonCount(0, 'data.statements');
    }

    public function test_employee_sees_own_published_statements(): void
    {
        $user = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord(['user_id' => $user->id]);

        $statement = $this->makeStatement([
            'employee_id' => $employee->id,
            'status' => SalaryStatement::STATUS_PUBLISHED,
        ]);

        $response = $this->actingAs($user, 'sanctum')->getJson('/api/v1/salary-statements');

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonCount(1, 'data.statements')
            ->assertJsonPath('data.statements.0.id', $statement->id)
            ->assertJsonPath('data.statements.0.net_salary', 6062500);
    }

    public function test_employee_cannot_view_another_employees_statement(): void
    {
        $user1 = $this->makeEmployeeUser();
        $employee1 = $this->makeEmployeeRecord(['user_id' => $user1->id]);

        $user2 = $this->makeEmployeeUser();
        $employee2 = $this->makeEmployeeRecord(['user_id' => $user2->id]);

        $statement2 = $this->makeStatement([
            'employee_id' => $employee2->id,
            'status' => SalaryStatement::STATUS_PUBLISHED,
        ]);

        // User 1 tries to access statement 2
        $response = $this->actingAs($user1, 'sanctum')->getJson("/api/v1/salary-statements/{$statement2->id}");

        $response->assertStatus(403);
    }

    public function test_employee_can_view_own_statement_detail(): void
    {
        $user = $this->makeEmployeeUser();
        $employee = $this->makeEmployeeRecord(['user_id' => $user->id]);

        $statement = $this->makeStatement([
            'employee_id' => $employee->id,
            'status' => SalaryStatement::STATUS_PUBLISHED,
        ]);

        $response = $this->actingAs($user, 'sanctum')->getJson("/api/v1/salary-statements/{$statement->id}");

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.statement.id', $statement->id)
            ->assertJsonPath('data.statement.net_salary', 6062500)
            ->assertJsonCount(3, 'data.statement.earnings')
            ->assertJsonCount(3, 'data.statement.deductions')
            ->assertJsonPath('data.statement.earnings.0.label', 'Gaji Pokok');
    }
}
