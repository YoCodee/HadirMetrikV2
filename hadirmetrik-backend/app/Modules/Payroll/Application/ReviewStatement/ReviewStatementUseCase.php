<?php

namespace App\Modules\Payroll\Application\ReviewStatement;

use App\Modules\Payroll\Application\Exceptions\StatementNotFoundException;
use App\Modules\Payroll\Application\Exceptions\StateNotTransitionableException;
use App\Modules\Payroll\Infrastructure\Models\PayrollPeriod;
use App\Modules\Payroll\Infrastructure\Models\SalaryStatement;
use Carbon\CarbonImmutable;

final class ReviewStatementUseCase
{
    public function execute(int $statementId, int $actorUserId): SalaryStatement
    {
        /** @var SalaryStatement|null $statement */
        $statement = SalaryStatement::query()->with('period')->find($statementId);
        if ($statement === null) {
            throw new StatementNotFoundException();
        }

        if ($statement->status === SalaryStatement::STATUS_PUBLISHED) {
            throw new StateNotTransitionableException('Slip gaji yang sudah dipublikasikan tidak dapat diubah.');
        }

        $now = CarbonImmutable::now();
        $statement->update([
            'status' => SalaryStatement::STATUS_REVIEWED,
            'reviewed_by' => $actorUserId,
            'reviewed_at' => $now,
        ]);

        // Check if all statements in the period are now reviewed
        $period = $statement->period;
        if ($period && $period->status === PayrollPeriod::STATUS_DRAFT) {
            $hasUnreviewed = SalaryStatement::query()
                ->where('payroll_period_id', $period->id)
                ->where('status', SalaryStatement::STATUS_DRAFT)
                ->exists();

            if (! $hasUnreviewed) {
                $period->update([
                    'status' => PayrollPeriod::STATUS_REVIEWED,
                ]);
            }
        }

        return $statement->fresh(['components', 'period']);
    }
}
