<?php

namespace App\Http\Requests;

use Closure;
use Illuminate\Foundation\Http\FormRequest;

class StoreOrderMessageRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'body' => ['required', 'string', 'max:500', function (string $attribute, mixed $value, Closure $fail): void {
                // shortcut: no detecta números en palabras ni partidos en varios mensajes; para eso está «Reportar».
                if (is_string($value) && preg_match('/(?:\p{Nd}[^\p{L}\p{N}]{0,4}){8}/u', $value)) {
                    $fail('Por tu seguridad, no se pueden mandar números de teléfono.');
                }
            }],
            'idempotency_key' => ['required', 'string', 'min:8', 'max:64'],
        ];
    }

    public function messages(): array
    {
        return [
            'body.required' => 'Escribí un mensaje.',
            'body.max' => 'El mensaje es muy largo. Usá menos de 500 letras.',
        ];
    }
}
