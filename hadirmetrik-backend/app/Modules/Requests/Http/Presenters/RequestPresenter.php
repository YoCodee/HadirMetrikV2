<?php

namespace App\Modules\Requests\Http\Presenters;

use App\Modules\Employees\Contracts\EmployeeDirectory;
use App\Modules\Identity\Contracts\UserDirectory;
use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;
use App\Modules\Requests\Infrastructure\Models\RequestApproval;
use App\Modules\Requests\Infrastructure\Models\RequestAttachment;

final class RequestPresenter
{
    public function __construct(
        private readonly EmployeeDirectory $employees,
        private readonly UserDirectory $users,
    ) {}

    /**
     * @return array<string, mixed>
     */
    public function summary(AdministrativeRequest $request): array
    {
        $employee = $this->employees->findById($request->employee_id);

        return [
            'id' => $request->id,
            'employee_id' => $request->employee_id,
            'employee_name' => $employee?->name ?? 'Unknown',
            'employee_number' => $employee?->employeeNumber ?? '',
            'request_type' => $request->request_type,
            'category' => $request->category,
            'special_reason' => $request->special_reason,
            'start_date' => $request->start_date?->format('Y-m-d'),
            'end_date' => $request->end_date?->format('Y-m-d'),
            'day_portion' => $request->day_portion,
            'day_count' => $request->day_count,
            'overtime_date' => $request->overtime_date?->format('Y-m-d'),
            'overtime_hours' => $request->overtime_hours,
            'reason' => $request->reason,
            'status' => $request->status,
            'submitted_at' => $request->submitted_at?->toIso8601String(),
            'decided_at' => $request->decided_at?->toIso8601String(),
            'cancelled_at' => $request->cancelled_at?->toIso8601String(),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    public function detail(AdministrativeRequest $request): array
    {
        $request->loadMissing(['approvals', 'attachments']);

        $summary = $this->summary($request);

        $approverUserIds = $request->approvals
            ->pluck('approver_user_id')
            ->filter()
            ->unique()
            ->values()
            ->all();

        $userNames = $approverUserIds === [] ? [] : $this->users->namesByIds($approverUserIds);

        $approvals = $request->approvals
            ->sortBy(['round', 'step_order'])
            ->values()
            ->map(function (RequestApproval $a) use ($userNames) {
                return [
                    'id' => $a->id,
                    'round' => $a->round,
                    'step_order' => $a->step_order,
                    'approver_role' => $a->approver_role,
                    'approver_user_id' => $a->approver_user_id,
                    'approver_name' => $a->approver_user_id !== null ? ($userNames[$a->approver_user_id] ?? 'Approver') : null,
                    'status' => $a->status,
                    'note' => $a->note,
                    'decided_at' => $a->decided_at?->toIso8601String(),
                ];
            })
            ->all();

        $attachments = $request->attachments
            ->map(function (RequestAttachment $att) {
                return [
                    'id' => $att->id,
                    'kind' => $att->kind,
                    'original_name' => $att->original_name,
                    'mime_type' => $att->mime_type,
                    'size_bytes' => $att->size_bytes,
                    'download_url' => route('api.v1.requests.attachments.download', ['attachment' => $att->id], false),
                ];
            })
            ->all();

        return array_merge($summary, [
            'approvals' => $approvals,
            'attachments' => $attachments,
        ]);
    }
}
