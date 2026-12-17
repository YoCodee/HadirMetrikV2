<?php

namespace App\Modules\Payroll\Application\GenerateStatements;

use App\Modules\Employees\Contracts\EmployeeDirectory;
use App\Modules\Payroll\Application\Exceptions\PeriodNotFoundException;
use App\Modules\Payroll\Application\Exceptions\StateNotTransitionableException;
use App\Modules\Payroll\Infrastructure\Models\PayrollPeriod;
use App\Modules\Payroll\Infrastructure\Models\SalaryComponent;
use App\Modules\Payroll\Infrastructure\Models\SalaryStatement;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

final class GeneratePayrollStatementsUseCase
{
    public function __construct(
        private readonly EmployeeDirectory $employeeDirectory,
    ) {}

    public function execute(int $periodId, int $actorUserId): PayrollPeriod
    {
        /** @var PayrollPeriod|null $period */
        $period = PayrollPeriod::query()->find($periodId);
        if ($period === null) {
            throw new PeriodNotFoundException();
        }

        if ($period->status === PayrollPeriod::STATUS_PUBLISHED) {
            throw new StateNotTransitionableException('Periode yang sudah dipublikasikan tidak dapat di-generate ulang.');
        }

        // Active employees
        $activeEmployees = DB::table('employees')
            ->where('employment_status', '!=', 'terminated')
            ->get();

        DB::transaction(function () use ($period, $activeEmployees) {
            foreach ($activeEmployees as $emp) {
                // Check if live statement already exists for this period
                /** @var SalaryStatement|null $statement */
                $statement = SalaryStatement::query()
                    ->where('payroll_period_id', $period->id)
                    ->where('employee_id', $emp->id)
                    ->whereNotIn('status', [SalaryStatement::STATUS_SUPERSEDED, SalaryStatement::STATUS_CANCELLED])
                    ->first();

                // Check compensation package
                $compensation = DB::table('employee_compensations')
                    ->where('employee_id', $emp->id)
                    ->where('effective_from', '<=', $period->ends_on)
                    ->where(function ($q) use ($period) {
                        $q->whereNull('effective_to')
                          ->orWhere('effective_to', '>=', $period->starts_on);
                    })
                    ->latest('effective_from')
                    ->first();

                $baseSalary = $compensation ? (float) $compensation->base_salary : 5200000.0;
                $transportAllowance = $compensation ? (float) $compensation->transport_allowance : 550000.0;
                $mealAllowance = $compensation ? (float) $compensation->meal_allowance : 660000.0;

                // Check approved overtime requests in this period
                $overtimeHours = 0.0;
                if (Schema::hasTable('administrative_requests')) {
                    $overtimeHours = (float) DB::table('administrative_requests')
                        ->where('employee_id', $emp->id)
                        ->where('request_type', 'lembur')
                        ->where('status', 'approved')
                        ->whereBetween('overtime_date', [$period->starts_on, $period->ends_on])
                        ->sum('overtime_hours');
                }

                $overtimeRate = 45000.0;
                $overtimeAmount = $overtimeHours * $overtimeRate;

                // Check approved late attendance records in this period
                $lateCount = 0;
                if (Schema::hasTable('attendance_records')) {
                    $lateCount = (int) DB::table('attendance_records')
                        ->where('employee_id', $emp->id)
                        ->whereBetween('work_date', [$period->starts_on, $period->ends_on])
                        ->where('status', 'accepted')
                        ->where('late_minutes', '>', 5)
                        ->count();
                }

                $latePenaltyRate = 25000.0;
                $latePenaltyAmount = $lateCount * $latePenaltyRate;

                // Deductions (BPJS & PPh21)
                $bpjsKesehatan = round($baseSalary * 0.01);
                $bpjsKetenagakerjaan = round($baseSalary * 0.03);
                $pph21 = round(($baseSalary + $transportAllowance + $mealAllowance) * 0.02);

                $earningsList = [
                    [
                        'kind' => SalaryComponent::KIND_EARNING,
                        'code' => SalaryComponent::CODE_BASE_SALARY,
                        'label' => 'Gaji Pokok',
                        'explanation' => 'Sesuai kontrak',
                        'quantity' => 1.0,
                        'rate' => $baseSalary,
                        'amount' => $baseSalary,
                        'source' => 'compensation',
                        'sort_order' => 1,
                    ],
                    [
                        'kind' => SalaryComponent::KIND_EARNING,
                        'code' => SalaryComponent::CODE_TRANSPORT,
                        'label' => 'Tunjangan Transport',
                        'explanation' => 'Tunjangan transport bulanan',
                        'quantity' => 22.0,
                        'rate' => round($transportAllowance / 22),
                        'amount' => $transportAllowance,
                        'source' => 'compensation',
                        'sort_order' => 2,
                    ],
                    [
                        'kind' => SalaryComponent::KIND_EARNING,
                        'code' => SalaryComponent::CODE_MEAL,
                        'label' => 'Tunjangan Makan',
                        'explanation' => 'Tunjangan makan bulanan',
                        'quantity' => 22.0,
                        'rate' => round($mealAllowance / 22),
                        'amount' => $mealAllowance,
                        'source' => 'compensation',
                        'sort_order' => 3,
                    ],
                ];

                if ($overtimeHours > 0) {
                    $earningsList[] = [
                        'kind' => SalaryComponent::KIND_EARNING,
                        'code' => SalaryComponent::CODE_OVERTIME,
                        'label' => 'Lembur',
                        'explanation' => "{$overtimeHours} jam × Rp " . number_format($overtimeRate, 0, ',', '.'),
                        'quantity' => $overtimeHours,
                        'rate' => $overtimeRate,
                        'amount' => $overtimeAmount,
                        'source' => 'request',
                        'sort_order' => 4,
                    ];
                }

                $deductionsList = [
                    [
                        'kind' => SalaryComponent::KIND_DEDUCTION,
                        'code' => SalaryComponent::CODE_BPJS_KESEHATAN,
                        'label' => 'BPJS Kesehatan',
                        'explanation' => '1% dari gaji pokok',
                        'quantity' => 1.0,
                        'rate' => $bpjsKesehatan,
                        'amount' => $bpjsKesehatan,
                        'source' => 'compensation',
                        'sort_order' => 10,
                    ],
                    [
                        'kind' => SalaryComponent::KIND_DEDUCTION,
                        'code' => SalaryComponent::CODE_BPJS_KETENAGAKERJAAN,
                        'label' => 'BPJS Ketenagakerjaan',
                        'explanation' => 'JHT 2% + JP 1%',
                        'quantity' => 1.0,
                        'rate' => $bpjsKetenagakerjaan,
                        'amount' => $bpjsKetenagakerjaan,
                        'source' => 'compensation',
                        'sort_order' => 11,
                    ],
                    [
                        'kind' => SalaryComponent::KIND_DEDUCTION,
                        'code' => SalaryComponent::CODE_PPH21,
                        'label' => 'PPh 21',
                        'explanation' => 'Tarif efektif bulanan kategori A',
                        'quantity' => 1.0,
                        'rate' => $pph21,
                        'amount' => $pph21,
                        'source' => 'compensation',
                        'sort_order' => 12,
                    ],
                ];

                if ($lateCount > 0) {
                    $deductionsList[] = [
                        'kind' => SalaryComponent::KIND_DEDUCTION,
                        'code' => SalaryComponent::CODE_LATE_PENALTY,
                        'label' => 'Keterlambatan',
                        'explanation' => "Terlambat {$lateCount}x di atas 5 menit",
                        'quantity' => (float) $lateCount,
                        'rate' => $latePenaltyRate,
                        'amount' => $latePenaltyAmount,
                        'source' => 'attendance',
                        'sort_order' => 13,
                    ];
                }

                $totalEarnings = array_sum(array_column($earningsList, 'amount'));
                $totalDeductions = array_sum(array_column($deductionsList, 'amount'));
                $netSalary = max(0.0, $totalEarnings - $totalDeductions);

                $flags = [];
                if ($lateCount > 0) {
                    $flags[] = 'late_deduction';
                }
                if ($overtimeHours > 20) {
                    $flags[] = 'overtime_over_20h';
                }

                if ($statement === null) {
                    $statement = SalaryStatement::query()->create([
                        'payroll_period_id' => $period->id,
                        'employee_id' => $emp->id,
                        'employee_compensation_id' => $compensation?->id,
                        'version' => 1,
                        'currency' => 'IDR',
                        'total_earnings' => $totalEarnings,
                        'total_deductions' => $totalDeductions,
                        'net_salary' => $netSalary,
                        'status' => SalaryStatement::STATUS_DRAFT,
                        'flags' => $flags,
                    ]);
                } else {
                    $statement->update([
                        'employee_compensation_id' => $compensation?->id,
                        'total_earnings' => $totalEarnings,
                        'total_deductions' => $totalDeductions,
                        'net_salary' => $netSalary,
                        'flags' => $flags,
                    ]);
                    $statement->components()->delete();
                }

                foreach (array_merge($earningsList, $deductionsList) as $c) {
                    $c['salary_statement_id'] = $statement->id;
                    SalaryComponent::query()->create($c);
                }
            }
        });

        return $period->fresh(['statements.components']);
    }
}
