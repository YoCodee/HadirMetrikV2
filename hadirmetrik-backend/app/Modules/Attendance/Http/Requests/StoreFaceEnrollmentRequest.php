<?php

namespace App\Modules\Attendance\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

class StoreFaceEnrollmentRequest extends FormRequest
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
            'provider' => ['nullable', 'string', 'max:50'],
            'template_ref' => ['nullable', 'string', 'max:255'],
            'sample_count' => ['required', 'integer', 'min:1', 'max:20'],
            'metadata' => ['nullable', 'array'],
            'photos' => ['nullable', 'array'],
            'photos.*' => ['nullable', 'file', 'image', 'max:15360'],
        ];
    }

    protected function prepareForValidation(): void
    {
        if ($this->has('sample_count')) {
            $this->merge(['sample_count' => (int) $this->input('sample_count')]);
        } elseif ($this->hasFile('photos')) {
            $this->merge(['sample_count' => count((array) $this->file('photos'))]);
        }

        if (is_string($this->input('metadata'))) {
            $decoded = json_decode($this->input('metadata'), true);
            if (is_array($decoded)) {
                $this->merge(['metadata' => $decoded]);
            }
        }
    }
}
