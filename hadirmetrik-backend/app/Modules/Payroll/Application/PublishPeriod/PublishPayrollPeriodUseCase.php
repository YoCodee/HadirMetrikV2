<?php

namespace App\Modules\Payroll\Application\PublishPeriod;

use App\Modules\Payroll\Application\Exceptions\PeriodNotFoundException;
use App\Modules\Payroll\Application\Exceptions\PeriodNotReadyException;
use App\Modules\Payroll\Application\Exceptions\StateNotTransitionableException;
use App\Modules\Payroll\Infrastructure\Models\PayrollPeriod;
use App\Modules\Payroll\Infrastructure\Models\SalaryPublicationEvent;
use App\Modules\Payroll\Infrastructure\Models\SalaryStatement;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class PublishPayrollPeriodUseCase
{
    /**
     * @return array{
     *     period: string,
     *     status: string,
     *     published_at: string,
     *     statement_count: int
     * }
     */
    public function execute(int $periodId, int $actorUserId, ?string $idempotencyKey = null): array
    {
        /** @var PayrollPeriod|null $period */
        $period = PayrollPeriod::query()->find($periodId);
        if ($period === null) {
            throw new PeriodNotFoundException();
        }

        // Check idempotency replay
        if ($idempotencyKey !== null) {
            $existingEvent = SalaryPublicationEvent::query()
                ->where('idempotency_key', $idempotencyKey)
                ->first();

            if ($existingEvent !== null) {
                return [
                    'period' => $period->period,
                    'status' => $period->status,
                    'published_at' => $existingEvent->recorded_at?->toIso8601String() ?? CarbonImmutable::now()->toIso8601String(),
                    'statement_count' => (int) $existingEvent->statement_count,
                ];
            }
        }

        if ($period->status === PayrollPeriod::STATUS_PUBLISHED) {
            throw new StateNotTransitionableException('Periode penggajian ini sudah dipublikasikan.');
        }

        if ($period->status !== PayrollPeriod::STATUS_APPROVED) {
            throw new PeriodNotReadyException('Periode belum disetujui untuk publikasi.');
        }

        return DB::transaction(function () use ($period, $actorUserId, $idempotencyKey) {
            $now = CarbonImmutable::now();

            $statementCount = SalaryStatement::query()
                ->where('payroll_period_id', $period->id)
                ->whereIn('status', [SalaryStatement::STATUS_REVIEWED, SalaryStatement::STATUS_DRAFT])
                ->update([
                    'status' => SalaryStatement::STATUS_PUBLISHED,
                    'published_at' => $now,
                ]);

            $period->update([
                'status' => PayrollPeriod::STATUS_PUBLISHED,
                'published_by' => $actorUserId,
                'published_at' => $now,
            ]);

            SalaryPublicationEvent::query()->create([
                'payroll_period_id' => $period->id,
                'salary_statement_id' => null,
                'action' => 'period.published',
                'actor_user_id' => $actorUserId,
                'statement_count' => $statementCount,
                'idempotency_key' => $idempotencyKey,
                'recorded_at' => $now,
            ]);

            return [
                'period' => $period->period,
                'status' => PayrollPeriod::STATUS_PUBLISHED,
                'published_at' => $now->toIso8601String(),
                'statement_count' => $statementCount,
            ];
        });
    }
}
