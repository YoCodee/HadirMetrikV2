<?php

namespace App\Modules\Payroll\Application\ApprovePeriod;

use App\Modules\Payroll\Application\Exceptions\PeriodNotFoundException;
use App\Modules\Payroll\Application\Exceptions\PeriodNotReadyException;
use App\Modules\Payroll\Application\Exceptions\StateNotTransitionableException;
use App\Modules\Payroll\Infrastructure\Models\PayrollPeriod;
use App\Modules\Payroll\Infrastructure\Models\SalaryStatement;
use Carbon\CarbonImmutable;

final class ApprovePayrollPeriodUseCase
{
    public function execute(int $periodId, int $actorUserId): PayrollPeriod
    {
        /** @var PayrollPeriod|null $period */
        $period = PayrollPeriod::query()->find($periodId);
        if ($period === null) {
            throw new PeriodNotFoundException();
        }

        if ($period->status === PayrollPeriod::STATUS_PUBLISHED) {
            throw new StateNotTransitionableException('Periode sudah dipublikasikan.');
        }

        $hasUnreviewed = SalaryStatement::query()
            ->where('payroll_period_id', $period->id)
            ->where('status', SalaryStatement::STATUS_DRAFT)
            ->exists();

        if ($hasUnreviewed) {
            throw new PeriodNotReadyException('Masih ada slip gaji yang belum ditinjau.');
        }

        $period->update([
            'status' => PayrollPeriod::STATUS_APPROVED,
            'approved_by' => $actorUserId,
            'approved_at' => CarbonImmutable::now(),
        ]);

        return $period->fresh();
    }
}
