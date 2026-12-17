<?php

namespace App\Modules\Payroll\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Payroll\Application\ApprovePeriod\ApprovePayrollPeriodUseCase;
use App\Modules\Payroll\Application\Exceptions\PeriodNotFoundException;
use App\Modules\Payroll\Application\GenerateStatements\GeneratePayrollStatementsUseCase;
use App\Modules\Payroll\Application\PublishPeriod\PublishPayrollPeriodUseCase;
use App\Modules\Payroll\Http\Presenters\SalaryPresenter;
use App\Modules\Payroll\Infrastructure\Models\PayrollPeriod;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;

final class HrPayrollPeriodController extends Controller
{
    public function __construct(
        private readonly SalaryPresenter $presenter,
        private readonly GeneratePayrollStatementsUseCase $generateStatements,
        private readonly ApprovePayrollPeriodUseCase $approvePeriod,
        private readonly PublishPayrollPeriodUseCase $publishPeriod,
    ) {}

    public function index(Request $request): ApiResponse
    {
        $periods = PayrollPeriod::query()->latest('period')->get();

        return ApiResponse::success([
            'periods' => $periods->map(fn (PayrollPeriod $p): array => $this->presenter->period($p))->all(),
        ]);
    }

    public function store(Request $request): ApiResponse
    {
        $validated = $request->validate([
            'period' => ['required', 'string', 'regex:/^[0-9]{4}-(0[1-9]|1[0-2])$/', 'unique:payroll_periods,period'],
            'starts_on' => ['required', 'date_format:Y-m-d'],
            'ends_on' => ['required', 'date_format:Y-m-d', 'after_or_equal:starts_on'],
            'pay_date' => ['required', 'date_format:Y-m-d'],
        ]);

        $period = PayrollPeriod::query()->create($validated);

        return ApiResponse::success([
            'period' => $this->presenter->period($period),
        ], 'Periode penggajian berhasil dibuat.', 201);
    }

    public function show(int $id): ApiResponse
    {
        /** @var PayrollPeriod|null $period */
        $period = PayrollPeriod::query()->withCount('statements')->find($id);
        if ($period === null) {
            throw new PeriodNotFoundException();
        }

        $detail = $this->presenter->period($period);
        $detail['statement_count'] = $period->statements_count ?? 0;

        return ApiResponse::success([
            'period' => $detail,
        ]);
    }

    public function generate(Request $request, int $id): ApiResponse
    {
        $actorUserId = (int) $request->user()->getAuthIdentifier();
        $period = $this->generateStatements->execute($id, $actorUserId);

        return ApiResponse::success([
            'period' => $this->presenter->period($period),
            'statement_count' => $period->statements()->count(),
        ], 'Draft slip gaji berhasil dibuat.');
    }

    public function approve(Request $request, int $id): ApiResponse
    {
        $actorUserId = (int) $request->user()->getAuthIdentifier();
        $period = $this->approvePeriod->execute($id, $actorUserId);

        return ApiResponse::success([
            'period' => $this->presenter->period($period),
        ], 'Periode penggajian disetujui untuk publikasi.');
    }

    public function publish(Request $request, int $id): ApiResponse
    {
        $actorUserId = (int) $request->user()->getAuthIdentifier();
        $idempotencyKey = $request->header('Idempotency-Key') ?? $request->input('idempotency_key');

        $result = $this->publishPeriod->execute($id, $actorUserId, $idempotencyKey);

        return ApiResponse::success($result, 'Periode penggajian berhasil dipublikasikan.');
    }
}
