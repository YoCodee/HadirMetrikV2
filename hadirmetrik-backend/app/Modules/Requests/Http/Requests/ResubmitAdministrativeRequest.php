<?php

namespace App\Modules\Requests\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

final class ResubmitAdministrativeRequest extends FormRequest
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
            'reason' => ['nullable', 'string', 'min:10'],
            'start_date' => ['nullable', 'date_format:Y-m-d'],
            'end_date' => ['nullable', 'date_format:Y-m-d', 'after_or_equal:start_date'],
            'day_portion' => ['nullable', 'string', 'in:full,morning,afternoon'],
            'day_count' => ['nullable', 'numeric', 'min:0.5'],
        ];
    }
}
