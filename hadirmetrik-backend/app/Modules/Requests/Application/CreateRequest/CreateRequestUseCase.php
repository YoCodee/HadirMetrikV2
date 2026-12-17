<?php

namespace App\Modules\Requests\Application\CreateRequest;

use App\Modules\Employees\Contracts\EmployeeDirectory;
use App\Modules\Requests\Application\Exceptions\EvidenceRequired;
use App\Modules\Requests\Application\Exceptions\InsufficientLeaveQuota;
use App\Modules\Requests\Application\GetLeaveSummary\GetLeaveSummaryUseCase;
use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;
use App\Modules\Requests\Infrastructure\Models\RequestApproval;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class CreateRequestUseCase
{
    public function __construct(
        private readonly EmployeeDirectory $employeeDirectory,
        private readonly GetLeaveSummaryUseCase $leaveSummary,
    ) {}

    /**
     * @param array{
     *     employee_id: int,
     *     request_type: string,
     *     category?: ?string,
     *     special_reason?: ?string,
     *     start_date: string,
     *     end_date: string,
     *     day_portion?: ?string,
     *     day_count?: ?float,
     *     overtime_date?: ?string,
     *     overtime_hours?: ?float,
     *     reason: string,
     *     has_doctor_note?: bool,
     *     has_assignment_letter?: bool
     * } $data
     */
    public function execute(array $data): AdministrativeRequest
    {
        $employee = $this->employeeDirectory->findById($data['employee_id']);
        if ($employee === null) {
            throw new \InvalidArgumentException('Employee not found.');
        }

        $requestType = $data['request_type'];
        $category = $data['category'] ?? ($requestType === AdministrativeRequest::TYPE_CUTI ? 'tahunan' : 'pribadi');
        $dayCount = $data['day_count'] ?? 1.0;

        // 1. Quota validation for cuti tahunan
        if ($requestType === AdministrativeRequest::TYPE_CUTI && $category === 'tahunan') {
            $summary = $this->leaveSummary->execute($data['employee_id']);
            $available = $summary['annual_remaining'] - $summary['annual_pending'];
            if ($dayCount > $available) {
                throw new InsufficientLeaveQuota();
            }
        }

        // 2. Evidence validation for sick leave > 1 day
        if ($requestType === AdministrativeRequest::TYPE_IZIN && $category === 'sakit' && $dayCount > 1.0) {
            if (empty($data['has_doctor_note'])) {
                throw new EvidenceRequired('Surat keterangan dokter wajib dilampirkan untuk sakit lebih dari 1 hari.');
            }
        }

        // 3. Evidence validation for dinas luar
        if ($requestType === AdministrativeRequest::TYPE_IZIN && $category === 'dinas_luar') {
            if (empty($data['has_assignment_letter'])) {
                throw new EvidenceRequired('Surat tugas dinas wajib dilampirkan untuk dinas luar.');
            }
        }

        // 4. Resolve supervisor
        $supervisorUserId = null;
        if ($employee->managerId !== null) {
            $manager = $this->employeeDirectory->findById($employee->managerId);
            if ($manager !== null && $manager->userId !== null) {
                $supervisorUserId = $manager->userId;
            }
        }

        return DB::transaction(function () use ($data, $requestType, $category, $dayCount, $supervisorUserId) {
            $initialStatus = $supervisorUserId !== null
                ? AdministrativeRequest::STATUS_SUBMITTED
                : AdministrativeRequest::STATUS_UNDER_REVIEW;

            $request = AdministrativeRequest::query()->create([
                'employee_id' => $data['employee_id'],
                'request_type' => $requestType,
                'category' => $category,
                'special_reason' => $data['special_reason'] ?? null,
                'start_date' => $data['start_date'],
                'end_date' => $data['end_date'],
                'day_portion' => $data['day_portion'] ?? 'full',
                'day_count' => $dayCount,
                'overtime_date' => $data['overtime_date'] ?? null,
                'overtime_hours' => $data['overtime_hours'] ?? null,
                'reason' => $data['reason'],
                'status' => $initialStatus,
                'submitted_at' => CarbonImmutable::now(),
            ]);

            if ($supervisorUserId !== null) {
                RequestApproval::query()->create([
                    'administrative_request_id' => $request->id,
                    'round' => 1,
                    'step_order' => 1,
                    'approver_role' => RequestApproval::ROLE_SUPERVISOR,
                    'approver_user_id' => $supervisorUserId,
                    'status' => RequestApproval::STATUS_PENDING,
                ]);

                RequestApproval::query()->create([
                    'administrative_request_id' => $request->id,
                    'round' => 1,
                    'step_order' => 2,
                    'approver_role' => RequestApproval::ROLE_HR,
                    'approver_user_id' => null,
                    'status' => RequestApproval::STATUS_PENDING,
                ]);
            } else {
                // No supervisor: step 1 skipped, step 2 (HR) pending
                RequestApproval::query()->create([
                    'administrative_request_id' => $request->id,
                    'round' => 1,
                    'step_order' => 1,
                    'approver_role' => RequestApproval::ROLE_SUPERVISOR,
                    'approver_user_id' => null,
                    'status' => RequestApproval::STATUS_SKIPPED,
                    'decided_at' => CarbonImmutable::now(),
                ]);

                RequestApproval::query()->create([
                    'administrative_request_id' => $request->id,
                    'round' => 1,
                    'step_order' => 2,
                    'approver_role' => RequestApproval::ROLE_HR,
                    'approver_user_id' => null,
                    'status' => RequestApproval::STATUS_PENDING,
                ]);
            }

            return $request->load('approvals');
        });
    }
}
