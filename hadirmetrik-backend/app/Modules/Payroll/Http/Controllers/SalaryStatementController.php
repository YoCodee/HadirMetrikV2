<?php

namespace App\Modules\Payroll\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Modules\Payroll\Application\Exceptions\SalaryForbiddenException;
use App\Modules\Payroll\Application\Exceptions\StatementNotFoundException;
use App\Modules\Payroll\Application\Support\PayrollAccess;
use App\Modules\Payroll\Http\Presenters\SalaryPresenter;
use App\Modules\Payroll\Infrastructure\Models\SalaryStatement;
use App\Shared\Http\ApiResponse;
use Illuminate\Http\Request;

final class SalaryStatementController extends Controller
{
    public function __construct(
        private readonly PayrollAccess $access,
        private readonly SalaryPresenter $presenter,
    ) {}

    public function index(Request $request): ApiResponse
    {
        $user = $request->user();
        $employeeId = $this->access->employeeIdFor((int) $user->getAuthIdentifier());

        if ($employeeId === null) {
            return ApiResponse::success(['statements' => []]);
        }

        $statements = SalaryStatement::query()
            ->with('period')
            ->where('employee_id', $employeeId)
            ->where('status', SalaryStatement::STATUS_PUBLISHED)
            ->latest('published_at')
            ->get();

        return ApiResponse::success([
            'statements' => $statements->map(fn (SalaryStatement $s): array => $this->presenter->statementSummary($s))->all(),
        ]);
    }

    public function show(Request $request, int $id): ApiResponse
    {
        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();
        $role = (string) $user->role;

        /** @var SalaryStatement|null $statement */
        $statement = SalaryStatement::query()->with(['period', 'components'])->find($id);
        if ($statement === null) {
            throw new StatementNotFoundException();
        }

        // Karyawan hanya dapat melihat statement miliknya yang sudah PUBLISHED
        if (! $this->access->isHr($role)) {
            $employeeId = $this->access->employeeIdFor($userId);
            if ($statement->employee_id !== $employeeId) {
                throw new SalaryForbiddenException('Anda tidak dapat mengakses slip gaji karyawan lain.');
            }
            if ($statement->status !== SalaryStatement::STATUS_PUBLISHED) {
                throw new StatementNotFoundException('Slip gaji belum dipublikasikan.');
            }
        }

        return ApiResponse::success([
            'statement' => $this->presenter->statementDetail($statement),
        ]);
    }

    public function export(Request $request, int $id): \Illuminate\Http\Response|ApiResponse
    {
        $user = $request->user();
        $userId = (int) $user->getAuthIdentifier();
        $role = (string) $user->role;

        /** @var SalaryStatement|null $statement */
        $statement = SalaryStatement::query()->with(['period', 'components'])->find($id);
        if ($statement === null) {
            throw new StatementNotFoundException();
        }

        if (! $this->access->isHr($role)) {
            $employeeId = $this->access->employeeIdFor($userId);
            if ($statement->employee_id !== $employeeId) {
                throw new SalaryForbiddenException('Anda tidak dapat mengakses slip gaji karyawan lain.');
            }
            if ($statement->status !== SalaryStatement::STATUS_PUBLISHED) {
                throw new StatementNotFoundException('Slip gaji belum dipublikasikan.');
            }
        }

        $emp = \Illuminate\Support\Facades\DB::table('employees')->where('id', $statement->employee_id)->first();
        $companyName = \Illuminate\Support\Facades\DB::table('organization_settings')
            ->where('key', 'company_name')
            ->value('value') ?? 'HadirMetrik';

        $periodLabel = $statement->period?->label ?? ($statement->period?->code ?? 'Periode Gaji');
        $empName = $emp->full_name ?? 'Karyawan';
        $empNumber = $emp->employee_number ?? '-';
        $jobTitle = $emp->job_title ?? '-';

        $fmt = static fn (float $v): string => 'Rp ' . number_format((int) round($v), 0, ',', '.');

        $lines = [
            "SLIP GAJI RESMI — {$companyName}",
            "Periode   : {$periodLabel}",
            "Nama      : {$empName} ({$empNumber})",
            "Jabatan   : {$jobTitle}",
            str_repeat('-', 44),
            'PENDAPATAN:',
        ];
        foreach ($statement->components->where('kind', 'earning') as $c) {
            $lines[] = sprintf('  + %-24s %s', $c->label, $fmt((float) $c->amount));
        }
        $lines[] = sprintf('  TOTAL PENDAPATAN           %s', $fmt((float) $statement->total_earnings));
        $lines[] = '';
        $lines[] = 'POTONGAN:';
        foreach ($statement->components->where('kind', 'deduction') as $c) {
            $lines[] = sprintf('  - %-24s %s', $c->label, $fmt((float) $c->amount));
        }
        $lines[] = sprintf('  TOTAL POTONGAN             %s', $fmt((float) $statement->total_deductions));
        $lines[] = str_repeat('=', 44);
        $lines[] = sprintf('GAJI BERSIH (TAKE-HOME)      %s', $fmt((float) $statement->net_salary));

        return ApiResponse::success([
            'filename' => sprintf('slip-gaji-%s-%s.txt', strtolower(preg_replace('/[^a-zA-Z0-9]+/', '-', (string) $periodLabel)), $empNumber),
            'text' => implode("\n", $lines),
            'company_name' => $companyName,
            'period_label' => $periodLabel,
        ]);
    }
}
