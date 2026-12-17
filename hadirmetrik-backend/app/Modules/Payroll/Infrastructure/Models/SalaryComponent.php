<?php

namespace App\Modules\Payroll\Infrastructure\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'salary_statement_id',
    'kind',
    'code',
    'label',
    'explanation',
    'quantity',
    'rate',
    'amount',
    'source',
    'source_ref',
    'sort_order',
])]
class SalaryComponent extends Model
{
    public const KIND_EARNING = 'earning';
    public const KIND_DEDUCTION = 'deduction';

    public const CODE_BASE_SALARY = 'base_salary';
    public const CODE_TRANSPORT = 'transport';
    public const CODE_MEAL = 'meal';
    public const CODE_OVERTIME = 'overtime';
    public const CODE_BONUS = 'bonus';
    public const CODE_ATTENDANCE_INCENTIVE = 'attendance_incentive';
    public const CODE_BPJS_KESEHATAN = 'bpjs_kesehatan';
    public const CODE_BPJS_KETENAGAKERJAAN = 'bpjs_ketenagakerjaan';
    public const CODE_PPH21 = 'pph21';
    public const CODE_LATE_PENALTY = 'late_penalty';
    public const CODE_ABSENCE = 'absence';
    public const CODE_MANUAL_ADJUSTMENT = 'manual_adjustment';

    protected function casts(): array
    {
        return [
            'quantity' => 'float',
            'rate' => 'float',
            'amount' => 'float',
            'sort_order' => 'integer',
        ];
    }

    public function statement(): BelongsTo
    {
        return $this->belongsTo(SalaryStatement::class, 'salary_statement_id');
    }
}
