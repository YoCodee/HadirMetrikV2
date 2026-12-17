<?php

namespace App\Modules\Payroll\Infrastructure\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable([
    'payroll_period_id',
    'employee_id',
    'employee_compensation_id',
    'version',
    'supersedes_statement_id',
    'currency',
    'total_earnings',
    'total_deductions',
    'net_salary',
    'status',
    'flags',
    'reviewed_by',
    'reviewed_at',
    'published_at',
])]
class SalaryStatement extends Model
{
    public const STATUS_DRAFT = 'draft';
    public const STATUS_REVIEWED = 'reviewed';
    public const STATUS_PUBLISHED = 'published';
    public const STATUS_SUPERSEDED = 'superseded';
    public const STATUS_CANCELLED = 'cancelled';

    protected $attributes = [
        'version' => 1,
        'currency' => 'IDR',
        'total_earnings' => 0,
        'total_deductions' => 0,
        'net_salary' => 0,
        'status' => self::STATUS_DRAFT,
        'flags' => '[]',
    ];

    protected function casts(): array
    {
        return [
            'version' => 'integer',
            'total_earnings' => 'float',
            'total_deductions' => 'float',
            'net_salary' => 'float',
            'flags' => 'array',
            'reviewed_at' => 'datetime',
            'published_at' => 'datetime',
        ];
    }

    public function period(): BelongsTo
    {
        return $this->belongsTo(PayrollPeriod::class, 'payroll_period_id');
    }

    public function components(): HasMany
    {
        return $this->hasMany(SalaryComponent::class, 'salary_statement_id')->orderBy('sort_order');
    }

    public function earnings(): HasMany
    {
        return $this->components()->where('kind', SalaryComponent::KIND_EARNING);
    }

    public function deductions(): HasMany
    {
        return $this->components()->where('kind', SalaryComponent::KIND_DEDUCTION);
    }
}
