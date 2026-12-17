<?php

namespace App\Modules\Requests\Application\GetLeaveSummary;

use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;
use Carbon\CarbonImmutable;

final class GetLeaveSummaryUseCase
{
    /**
     * @return array{
     *     annual_quota: int,
     *     annual_used: float,
     *     annual_pending: float,
     *     annual_remaining: float,
     *     sick_days_used: float,
     *     overtime_hours_this_month: float
     * }
     */
    public function execute(int $employeeId): array
    {
        $now = CarbonImmutable::now();
        $startOfYear = $now->startOfYear()->toDateString();
        $endOfYear = $now->endOfYear()->toDateString();
        $startOfMonth = $now->startOfMonth()->toDateString();
        $endOfMonth = $now->endOfMonth()->toDateString();

        $annualQuota = 12;

        $annualUsed = (float) AdministrativeRequest::query()
            ->where('employee_id', $employeeId)
            ->where('request_type', AdministrativeRequest::TYPE_CUTI)
            ->where(function ($q) {
                $q->where('category', 'tahunan')->orWhereNull('category');
            })
            ->where('status', AdministrativeRequest::STATUS_APPROVED)
            ->whereBetween('start_date', [$startOfYear, $endOfYear])
            ->sum('day_count');

        $annualPending = (float) AdministrativeRequest::query()
            ->where('employee_id', $employeeId)
            ->where('request_type', AdministrativeRequest::TYPE_CUTI)
            ->where(function ($q) {
                $q->where('category', 'tahunan')->orWhereNull('category');
            })
            ->whereIn('status', [AdministrativeRequest::STATUS_SUBMITTED, AdministrativeRequest::STATUS_UNDER_REVIEW])
            ->whereBetween('start_date', [$startOfYear, $endOfYear])
            ->sum('day_count');

        $sickDaysUsed = (float) AdministrativeRequest::query()
            ->where('employee_id', $employeeId)
            ->where('request_type', AdministrativeRequest::TYPE_IZIN)
            ->where('category', 'sakit')
            ->where('status', AdministrativeRequest::STATUS_APPROVED)
            ->whereBetween('start_date', [$startOfYear, $endOfYear])
            ->sum('day_count');

        $overtimeHoursThisMonth = (float) AdministrativeRequest::query()
            ->where('employee_id', $employeeId)
            ->where('request_type', AdministrativeRequest::TYPE_LEMBUR)
            ->where('status', AdministrativeRequest::STATUS_APPROVED)
            ->whereBetween('overtime_date', [$startOfMonth, $endOfMonth])
            ->sum('overtime_hours');

        $remaining = max(0.0, (float) ($annualQuota - $annualUsed));

        return [
            'annual_quota' => $annualQuota,
            'annual_used' => $annualUsed,
            'annual_pending' => $annualPending,
            'annual_remaining' => $remaining,
            'sick_days_used' => $sickDaysUsed,
            'overtime_hours_this_month' => $overtimeHoursThisMonth,
        ];
    }
}
