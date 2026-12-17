<?php

namespace App\Modules\Requests\Application\ResubmitRequest;

use App\Modules\Employees\Contracts\EmployeeDirectory;
use App\Modules\Requests\Application\Exceptions\RequestForbidden;
use App\Modules\Requests\Application\Exceptions\RequestNotFound;
use App\Modules\Requests\Application\Exceptions\RequestStateConflict;
use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;
use App\Modules\Requests\Infrastructure\Models\RequestApproval;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class ResubmitRequestUseCase
{
    public function __construct(
        private readonly EmployeeDirectory $employeeDirectory,
    ) {}

    /**
     * @param array{
     *     request_id: int,
     *     employee_id: int,
     *     reason?: ?string,
     *     start_date?: ?string,
     *     end_date?: ?string,
     *     day_portion?: ?string,
     *     day_count?: ?float
     * } $data
     */
    public function execute(array $data): AdministrativeRequest
    {
        $requestId = $data['request_id'];
        $employeeId = $data['employee_id'];

        /** @var AdministrativeRequest|null $request */
        $request = AdministrativeRequest::query()->with('approvals')->find($requestId);

        if ($request === null) {
            throw new RequestNotFound();
        }

        if ($request->employee_id !== $employeeId) {
            throw new RequestForbidden();
        }

        if ($request->status !== AdministrativeRequest::STATUS_NEEDS_REVISION) {
            throw new RequestStateConflict('Hanya pengajuan dengan status butuh revisi yang dapat diajukan kembali.');
        }

        $employee = $this->employeeDirectory->findById($employeeId);
        $supervisorUserId = null;
        if ($employee?->managerId !== null) {
            $manager = $this->employeeDirectory->findById($employee->managerId);
            $supervisorUserId = $manager?->userId;
        }

        return DB::transaction(function () use ($request, $data, $supervisorUserId) {
            $nextRound = (int) $request->approvals->max('round') + 1;
            $now = CarbonImmutable::now();

            $updateData = [
                'status' => $supervisorUserId !== null ? AdministrativeRequest::STATUS_SUBMITTED : AdministrativeRequest::STATUS_UNDER_REVIEW,
                'submitted_at' => $now,
            ];

            if (! empty($data['reason'])) {
                $updateData['reason'] = $data['reason'];
            }
            if (! empty($data['start_date'])) {
                $updateData['start_date'] = $data['start_date'];
            }
            if (! empty($data['end_date'])) {
                $updateData['end_date'] = $data['end_date'];
            }
            if (! empty($data['day_portion'])) {
                $updateData['day_portion'] = $data['day_portion'];
            }
            if (isset($data['day_count'])) {
                $updateData['day_count'] = $data['day_count'];
            }

            $request->update($updateData);

            if ($supervisorUserId !== null) {
                RequestApproval::query()->create([
                    'administrative_request_id' => $request->id,
                    'round' => $nextRound,
                    'step_order' => 1,
                    'approver_role' => RequestApproval::ROLE_SUPERVISOR,
                    'approver_user_id' => $supervisorUserId,
                    'status' => RequestApproval::STATUS_PENDING,
                ]);

                RequestApproval::query()->create([
                    'administrative_request_id' => $request->id,
                    'round' => $nextRound,
                    'step_order' => 2,
                    'approver_role' => RequestApproval::ROLE_HR,
                    'approver_user_id' => null,
                    'status' => RequestApproval::STATUS_PENDING,
                ]);
            } else {
                RequestApproval::query()->create([
                    'administrative_request_id' => $request->id,
                    'round' => $nextRound,
                    'step_order' => 1,
                    'approver_role' => RequestApproval::ROLE_SUPERVISOR,
                    'approver_user_id' => null,
                    'status' => RequestApproval::STATUS_SKIPPED,
                    'decided_at' => $now,
                ]);

                RequestApproval::query()->create([
                    'administrative_request_id' => $request->id,
                    'round' => $nextRound,
                    'step_order' => 2,
                    'approver_role' => RequestApproval::ROLE_HR,
                    'approver_user_id' => null,
                    'status' => RequestApproval::STATUS_PENDING,
                ]);
            }

            return $request->fresh(['approvals', 'attachments']);
        });
    }
}
