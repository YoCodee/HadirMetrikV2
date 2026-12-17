<?php

namespace App\Modules\Payroll\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Payroll\Application\Exceptions\StatementNotFoundException;
use App\Modules\Payroll\Application\ReviewStatement\ReviewStatementUseCase;
use App\Modules\Payroll\Http\Presenters\SalaryPresenter;
use App\Modules\Payroll\Infrastructure\Models\SalaryStatement;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;

final class HrSalaryStatementController extends Controller
{
    public function __construct(
        private readonly SalaryPresenter $presenter,
        private readonly ReviewStatementUseCase $reviewStatement,
    ) {}

    public function index(Request $request, int $periodId): ApiResponse
    {
        $query = SalaryStatement::query()
            ->with(['period', 'components'])
            ->where('payroll_period_id', $periodId);

        if ($request->filled('status')) {
            $query->where('status', $request->input('status'));
        }

        $statements = $query->latest('id')->get();

        return ApiResponse::success([
            'statements' => $statements->map(fn (SalaryStatement $s): array => $this->presenter->statementSummary($s))->all(),
        ]);
    }

    public function show(int $id): ApiResponse
    {
        /** @var SalaryStatement|null $statement */
        $statement = SalaryStatement::query()->with(['period', 'components'])->find($id);
        if ($statement === null) {
            throw new StatementNotFoundException();
        }

        return ApiResponse::success([
            'statement' => $this->presenter->statementDetail($statement),
        ]);
    }

    public function review(Request $request, int $id): ApiResponse
    {
        $actorUserId = (int) $request->user()->getAuthIdentifier();
        $statement = $this->reviewStatement->execute($id, $actorUserId);

        return ApiResponse::success([
            'statement' => $this->presenter->statementDetail($statement),
        ], 'Slip gaji berhasil ditandai telah ditinjau.');
    }

    public function addAdjustment(Request $request, int $id): ApiResponse
    {
        $validated = $request->validate([
            'kind' => ['required', 'in:earning,deduction'],
            'label' => ['required', 'string', 'min:2', 'max:120'],
            'amount' => ['required', 'numeric', 'min:1'],
            'reason' => ['required', 'string', 'min:3', 'max:500'],
        ]);

        $actorUserId = (int) $request->user()->getAuthIdentifier();

        $statement = \Illuminate\Support\Facades\DB::transaction(function () use ($id, $validated, $actorUserId, $request): SalaryStatement {
            /** @var SalaryStatement|null $statement */
            $statement = SalaryStatement::query()->lockForUpdate()->with(['period', 'components'])->find($id);
            if ($statement === null) {
                throw new StatementNotFoundException();
            }

            if (in_array($statement->status, [SalaryStatement::STATUS_PUBLISHED, SalaryStatement::STATUS_CANCELLED], true)) {
                throw \Illuminate\Validation\ValidationException::withMessages([
                    'statement' => ['Slip gaji yang sudah dipublikasikan atau dibatalkan tidak dapat disesuaikan.'],
                ]);
            }

            $before = [
                'total_earnings' => $statement->total_earnings,
                'total_deductions' => $statement->total_deductions,
                'net_salary' => $statement->net_salary,
            ];

            $maxSort = (int) ($statement->components->max('sort_order') ?? 0);

            \App\Modules\Payroll\Infrastructure\Models\SalaryComponent::create([
                'salary_statement_id' => $statement->id,
                'kind' => $validated['kind'],
                'code' => \App\Modules\Payroll\Infrastructure\Models\SalaryComponent::CODE_MANUAL_ADJUSTMENT,
                'label' => trim((string) $validated['label']),
                'explanation' => trim((string) $validated['reason']),
                'quantity' => 1,
                'rate' => (float) $validated['amount'],
                'amount' => (float) $validated['amount'],
                'source' => 'manual',
                'source_ref' => "hr_user:{$actorUserId}",
                'sort_order' => $maxSort + 10,
            ]);

            $statement->load('components');
            $totalEarnings = (float) $statement->components
                ->where('kind', \App\Modules\Payroll\Infrastructure\Models\SalaryComponent::KIND_EARNING)
                ->sum('amount');
            $totalDeductions = (float) $statement->components
                ->where('kind', \App\Modules\Payroll\Infrastructure\Models\SalaryComponent::KIND_DEDUCTION)
                ->sum('amount');

            $statement->update([
                'total_earnings' => $totalEarnings,
                'total_deductions' => $totalDeductions,
                'net_salary' => max(0.0, $totalEarnings - $totalDeductions),
            ]);

            try {
                app(\App\Modules\Audit\Contracts\AuditLogger::class)->log(
                    entityType: 'salary_statement',
                    entityId: (string) $statement->id,
                    action: 'salary_statement.adjustment_added',
                    beforeSnapshot: $before,
                    afterSnapshot: [
                        'total_earnings' => $statement->total_earnings,
                        'total_deductions' => $statement->total_deductions,
                        'net_salary' => $statement->net_salary,
                        'adjustment' => $validated,
                    ],
                    reason: trim((string) $validated['reason']),
                    actorUserId: $actorUserId,
                    ipAddress: $request->ip(),
                    userAgent: $request->userAgent(),
                );
            } catch (\Throwable) {
            }

            return $statement->fresh(['period', 'components']);
        });

        return ApiResponse::success([
            'statement' => $this->presenter->statementDetail($statement),
        ], 'Penyesuaian gaji berhasil ditambahkan dan total diperbarui.', 201);
    }
}
