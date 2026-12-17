<?php

namespace App\Modules\Requests\Infrastructure\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'administrative_request_id',
    'kind',
    'storage_disk',
    'object_key',
    'original_name',
    'mime_type',
    'size_bytes',
    'sha256',
    'uploaded_by',
])]
class RequestAttachment extends Model
{
    public const KIND_DOCTOR_NOTE = 'doctor_note';
    public const KIND_ASSIGNMENT_LETTER = 'assignment_letter';
    public const KIND_OTHER = 'other';

    protected function casts(): array
    {
        return [
            'size_bytes' => 'integer',
        ];
    }

    public function request(): BelongsTo
    {
        return $this->belongsTo(AdministrativeRequest::class, 'administrative_request_id');
    }
}
