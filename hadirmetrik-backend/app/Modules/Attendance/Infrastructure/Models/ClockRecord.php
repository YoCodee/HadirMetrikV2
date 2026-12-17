<?php

namespace App\Modules\Attendance\Infrastructure\Models;

use Illuminate\Database\Eloquent\Model;

class ClockRecord extends Model
{
    protected $table = 'clock_records';

    protected $fillable = [
        'user_id',
        'date',
        'clock_in',
        'clock_out',
        'latitude',
        'longitude',
        'accuracy_m',
        'distance_m',
        'inside_area',
        'work_location_id',
        'late_minutes',
        'face_score',
        'face_photo_path',
        'out_latitude',
        'out_longitude',
        'status',
        'source',
        'device_id',
        'idempotency_key',
        'synced_at',
    ];

    protected $casts = [
        'clock_in' => 'datetime',
        'clock_out' => 'datetime',
        'synced_at' => 'datetime',
        'inside_area' => 'boolean',
        'latitude' => 'float',
        'longitude' => 'float',
        'out_latitude' => 'float',
        'out_longitude' => 'float',
        'accuracy_m' => 'float',
        'distance_m' => 'integer',
        'late_minutes' => 'integer',
        'face_score' => 'float',
    ];
}
