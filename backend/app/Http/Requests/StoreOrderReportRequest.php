<?php

namespace App\Http\Requests;

use App\Models\OrderReport;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreOrderReportRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'reported_id' => ['required', 'integer'],
            'reason' => ['required', Rule::in(array_keys(OrderReport::REASONS))],
            'details' => ['nullable', 'string', 'max:500'],
        ];
    }

    public function messages(): array
    {
        return [
            'reason.*' => 'Elegí qué pasó.',
            'details.max' => 'Contanos en menos de 500 letras.',
        ];
    }
}
