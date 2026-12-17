<?php

namespace App\Modules\Requests\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

final class DecideApprovalRequest extends FormRequest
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
            'decision' => ['required', 'string', 'in:approved,rejected,needs_revision'],
            'note' => ['nullable', 'string'],
        ];
    }
}
