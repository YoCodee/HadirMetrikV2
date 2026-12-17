<?php

namespace App\Modules\Requests\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

final class StoreAdministrativeRequestRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'request_type' => ['required', 'string', 'in:cuti,izin,lembur'],
            'category' => ['nullable', 'string', 'max:24'],
            'special_reason' => ['nullable', 'string', 'max:24'],
            'start_date' => ['nullable', 'date_format:Y-m-d'],
            'end_date' => ['nullable', 'date_format:Y-m-d', 'after_or_equal:start_date'],
            'day_portion' => ['nullable', 'string', 'in:full,morning,afternoon'],
            'day_count' => ['nullable', 'numeric', 'min:0.5', 'max:90'],
            'overtime_date' => ['nullable', 'date_format:Y-m-d'],
            'overtime_hours' => ['nullable', 'numeric', 'min:0.5', 'max:24'],
            'reason' => ['required', 'string', 'min:10'],
            'has_doctor_note' => ['nullable', 'boolean'],
            'has_assignment_letter' => ['nullable', 'boolean'],
        ];
    }
}
