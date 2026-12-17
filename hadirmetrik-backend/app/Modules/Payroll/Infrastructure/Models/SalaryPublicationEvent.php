<?php

namespace App\Modules\Payroll\Infrastructure\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'payroll_period_id',
    'salary_statement_id',
    'action',
    'actor_user_id',
    'statement_count',
    'idempotency_key',
    'recorded_at',
])]
class SalaryPublicationEvent extends Model
{
    public $timestamps = false;

    protected function casts(): array
    {
        return [
            'statement_count' => 'integer',
            'recorded_at' => 'datetime',
        ];
    }

    public function period(): BelongsTo
    {
        return $this->belongsTo(PayrollPeriod::class, 'payroll_period_id');
    }

    public function statement(): BelongsTo
    {
        return $this->belongsTo(SalaryStatement::class, 'salary_statement_id');
    }
}
