<?php

namespace App\Modules\Payroll\Http\Presenters;

use App\Modules\Employees\Contracts\EmployeeDirectory;
use App\Modules\Payroll\Infrastructure\Models\PayrollPeriod;
use App\Modules\Payroll\Infrastructure\Models\SalaryComponent;
use App\Modules\Payroll\Infrastructure\Models\SalaryStatement;

final class SalaryPresenter
{
    public function __construct(
        private readonly EmployeeDirectory $employees,
    ) {}

    /**
     * @return array<string, mixed>
     */
    public function period(PayrollPeriod $period): array
    {
        return [
            'id' => $period->id,
            'period' => $period->period,
            'starts_on' => $period->starts_on?->format('Y-m-d'),
            'ends_on' => $period->ends_on?->format('Y-m-d'),
            'pay_date' => $period->pay_date?->format('Y-m-d'),
            'status' => $period->status,
            'approved_at' => $period->approved_at?->toIso8601String(),
            'published_at' => $period->published_at?->toIso8601String(),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    public function statementSummary(SalaryStatement $statement): array
    {
        $employee = $this->employees->findById($statement->employee_id);

        return [
            'id' => $statement->id,
            'payroll_period_id' => $statement->payroll_period_id,
            'period' => $statement->period?->period ?? '',
            'pay_date' => $statement->period?->pay_date?->format('Y-m-d') ?? '',
            'employee_id' => $statement->employee_id,
            'employee_name' => $employee?->name ?? 'Unknown',
            'employee_number' => $employee?->employeeNumber ?? '',
            'currency' => $statement->currency,
            'total_earnings' => $statement->total_earnings,
            'total_deductions' => $statement->total_deductions,
            'net_salary' => $statement->net_salary,
            'status' => $statement->status,
            'flags' => $statement->flags ?? [],
            'reviewed_at' => $statement->reviewed_at?->toIso8601String(),
            'published_at' => $statement->published_at?->toIso8601String(),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    public function statementDetail(SalaryStatement $statement): array
    {
        $statement->loadMissing(['period', 'components']);

        $summary = $this->statementSummary($statement);

        $earnings = $statement->components
            ->where('kind', SalaryComponent::KIND_EARNING)
            ->sortBy('sort_order')
            ->values()
            ->map(fn (SalaryComponent $c): array => $this->component($c))
            ->all();

        $deductions = $statement->components
            ->where('kind', SalaryComponent::KIND_DEDUCTION)
            ->sortBy('sort_order')
            ->values()
            ->map(fn (SalaryComponent $c): array => $this->component($c))
            ->all();

        return array_merge($summary, [
            'earnings' => $earnings,
            'deductions' => $deductions,
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    public function component(SalaryComponent $component): array
    {
        return [
            'id' => $component->id,
            'kind' => $component->kind,
            'code' => $component->code,
            'label' => $component->label,
            'explanation' => $component->explanation,
            'quantity' => $component->quantity,
            'rate' => $component->rate,
            'amount' => $component->amount,
            'source' => $component->source,
            'sort_order' => $component->sort_order,
        ];
    }
}
