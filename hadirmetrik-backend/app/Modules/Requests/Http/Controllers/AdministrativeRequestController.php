<?php

namespace App\Modules\Requests\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Requests\Application\CancelRequest\CancelRequestUseCase;
use App\Modules\Requests\Application\CreateRequest\CreateRequestUseCase;
use App\Modules\Requests\Application\GetLeaveSummary\GetLeaveSummaryUseCase;
use App\Modules\Requests\Application\ResubmitRequest\ResubmitRequestUseCase;
use App\Modules\Requests\Application\Support\RequestAccess;
use App\Modules\Requests\Http\Presenters\RequestPresenter;
use App\Modules\Requests\Http\Requests\ResubmitAdministrativeRequest;
use App\Modules\Requests\Http\Requests\StoreAdministrativeRequestRequest;
use App\Modules\Requests\Infrastructure\Models\AdministrativeRequest;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;

final class AdministrativeRequestController extends Controller
{
    public function __construct(
        private readonly RequestAccess $access,
        private readonly RequestPresenter $presenter,
        private readonly GetLeaveSummaryUseCase $leaveSummary,
        private readonly CreateRequestUseCase $createRequest,
        private readonly CancelRequestUseCase $cancelRequest,
        private readonly ResubmitRequestUseCase $resubmitRequest,
    ) {}

    public function summary(Request $request): ApiResponse
    {
        $user = $request->user();
        $employeeId = $this->access->employeeIdFor((int) $user->getAuthIdentifier());

        if ($employeeId === null) {
            return ApiResponse::success([
                'annual_quota' => 12,
                'annual_used' => 0.0,
                'annual_pending' => 0.0,
                'annual_remaining' => 12.0,
                'sick_days_used' => 0.0,
                'overtime_hours_this_month' => 0.0,
            ]);
        }

        $summary = $this->leaveSummary->execute($employeeId);

        return ApiResponse::success($summary);
    }

    public function index(Request $request): ApiResponse
    {
        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();
        $role = (string) $user->role;
        $employeeId = $this->access->employeeIdFor($userId);

        $query = AdministrativeRequest::query()->latest('submitted_at');

        if (! $this->access->isHr($role)) {
            if ($employeeId === null) {
                return ApiResponse::success(['requests' => []]);
            }
            $query->where('employee_id', $employeeId);
        } else {
            // HR can filter by employee_id if provided
            if ($request->filled('employee_id')) {
                $query->where('employee_id', (int) $request->input('employee_id'));
            }
        }

        if ($request->filled('type')) {
            $query->where('request_type', $request->input('type'));
        }

        if ($request->filled('status')) {
            $query->where('status', $request->input('status'));
        }

        $requests = $query->paginate((int) $request->input('per_page', 20));

        return ApiResponse::success([
            'requests' => collect($requests->items())
                ->map(fn (AdministrativeRequest $r): array => $this->presenter->summary($r))
                ->all(),
            'meta' => [
                'current_page' => $requests->currentPage(),
                'last_page' => $requests->lastPage(),
                'total' => $requests->total(),
            ],
        ]);
    }

    public function store(StoreAdministrativeRequestRequest $request): ApiResponse
    {
        $user = $request->user();
        $employeeId = $this->access->employeeIdFor((int) $user->getAuthIdentifier());

        if ($employeeId === null) {
            return ApiResponse::error('Akun belum terhubung dengan data karyawan.', 422);
        }

        $data = $request->validated();
        $data['employee_id'] = $employeeId;

        // Auto-calculate dates for overtime if only overtime_date is passed
        if (($data['request_type'] ?? '') === AdministrativeRequest::TYPE_LEMBUR) {
            $data['start_date'] = $data['overtime_date'] ?? date('Y-m-d');
            $data['end_date'] = $data['overtime_date'] ?? date('Y-m-d');
            $data['day_count'] = 0.0;
        }

        $adminRequest = $this->createRequest->execute($data);

        return ApiResponse::success([
            'request' => $this->presenter->detail($adminRequest),
        ], 'Pengajuan berhasil dibuat.', 201);
    }

    public function show(Request $request, int $id): ApiResponse
    {
        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();
        $role = (string) $user->role;

        /** @var AdministrativeRequest|null $adminRequest */
        $adminRequest = AdministrativeRequest::query()->find($id);

        if ($adminRequest === null || ! $this->access->canView($userId, $role, $adminRequest)) {
            return ApiResponse::error('Pengajuan tidak ditemukan.', 404);
        }

        return ApiResponse::success([
            'request' => $this->presenter->detail($adminRequest),
        ]);
    }

    public function cancel(Request $request, int $id): ApiResponse
    {
        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();
        $role = (string) $user->role;
        $employeeId = $this->access->employeeIdFor($userId) ?? 0;

        $cancelled = $this->cancelRequest->execute($id, $employeeId, $this->access->isHr($role));

        return ApiResponse::success([
            'request' => $this->presenter->detail($cancelled),
        ]);
    }

    public function resubmit(ResubmitAdministrativeRequest $request, int $id): ApiResponse
    {
        $user = $request->user();
        $employeeId = $this->access->employeeIdFor((int) $user->getAuthIdentifier());

        if ($employeeId === null) {
            return ApiResponse::error('Akun belum terhubung dengan data karyawan.', 422);
        }

        $data = $request->validated();
        $data['request_id'] = $id;
        $data['employee_id'] = $employeeId;

        $resubmitted = $this->resubmitRequest->execute($data);

        return ApiResponse::success([
            'request' => $this->presenter->detail($resubmitted),
        ]);
    }
}
