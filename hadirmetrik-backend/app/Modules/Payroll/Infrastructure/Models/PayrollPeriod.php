<?php

namespace App\Modules\Payroll\Infrastructure\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable([
    'period',
    'starts_on',
    'ends_on',
    'pay_date',
    'status',
    'approved_by',
    'published_by',
    'approved_at',
    'published_at',
])]
class PayrollPeriod extends Model
{
    public const STATUS_DRAFT = 'draft';
    public const STATUS_REVIEWED = 'reviewed';
    public const STATUS_APPROVED = 'approved';
    public const STATUS_PUBLISHED = 'published';

    protected $attributes = [
        'status' => self::STATUS_DRAFT,
    ];

    protected function casts(): array
    {
        return [
            'starts_on' => 'date:Y-m-d',
            'ends_on' => 'date:Y-m-d',
            'pay_date' => 'date:Y-m-d',
            'approved_at' => 'datetime',
            'published_at' => 'datetime',
        ];
    }

    public function statements(): HasMany
    {
        return $this->hasMany(SalaryStatement::class);
    }

    public function publicationEvents(): HasMany
    {
        return $this->hasMany(SalaryPublicationEvent::class);
    }
}
