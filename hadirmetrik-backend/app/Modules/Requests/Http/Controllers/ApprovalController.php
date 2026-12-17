<?php

namespace App\Modules\Requests\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Requests\Application\DecideApproval\DecideApprovalStepUseCase;
use App\Modules\Requests\Application\Support\RequestAccess;
use App\Modules\Requests\Http\Presenters\RequestPresenter;
use App\Modules\Requests\Http\Requests\DecideApprovalRequest;
use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;
use App\Modules\Requests\Infrastructure\Models\RequestApproval;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;

final class ApprovalController extends Controller
{
    public function __construct(
        private readonly RequestAccess $access,
        private readonly RequestPresenter $presenter,
        private readonly DecideApprovalStepUseCase $decideApproval,
    ) {}

    public function index(Request $request): ApiResponse
    {
        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();
        $role = (string) $user->role;
        $isHr = $this->access->isHr($role);

        $statusFilter = (string) $request->query('status', 'pending');

        // Find approval step records
        $query = RequestApproval::query();
        if ($statusFilter === 'pending') {
            $query->where('status', RequestApproval::STATUS_PENDING);
        } elseif ($statusFilter === 'approved') {
            $query->where('status', RequestApproval::STATUS_APPROVED);
        } elseif ($statusFilter === 'rejected') {
            $query->where('status', RequestApproval::STATUS_REJECTED);
        } elseif ($statusFilter !== 'all') {
            $query->where('status', RequestApproval::STATUS_PENDING);
        }

        if ($isHr) {
            // HR sees step 2 (or step 1 if HR is acting as supervisor)
            $query->where(function ($q) use ($userId) {
                $q->where('approver_role', RequestApproval::ROLE_HR)
                  ->orWhere('approver_user_id', $userId);
            });
        } else {
            // Regular supervisor only sees steps assigned to their user ID
            $query->where('approver_user_id', $userId);
        }

        $pendingApprovals = $query->with('request')->latest()->get();

        $items = $pendingApprovals->filter(fn (RequestApproval $a) => $a->request !== null)->map(function (RequestApproval $approval): array {
            return [
                'approval_id' => $approval->id,
                'approval_status' => $approval->status,
                'decision_note' => $approval->decision_note,
                'decided_at' => $approval->decided_at?->toIso8601String(),
                'round' => $approval->round,
                'step_order' => $approval->step_order,
                'approver_role' => $approval->approver_role,
                'request' => $this->presenter->summary($approval->request),
            ];
        })->values()->all();

        return ApiResponse::success([
            'approvals' => $items,
        ]);
    }

    public function decide(DecideApprovalRequest $request, int $id, int $step): ApiResponse
    {
        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();
        $role = (string) $user->role;

        $updatedRequest = $this->decideApproval->execute([
            'request_id' => $id,
            'step_order' => $step,
            'decision' => (string) $request->input('decision'),
            'note' => $request->input('note'),
            'user_id' => $userId,
            'user_role' => $role,
        ]);

        return ApiResponse::success([
            'request' => $this->presenter->detail($updatedRequest),
        ]);
    }
}
