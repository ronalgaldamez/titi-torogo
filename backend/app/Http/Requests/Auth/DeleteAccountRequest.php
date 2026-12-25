<?php

namespace App\Http\Requests\Auth;

use App\Enums\UserRole;
use Illuminate\Foundation\Http\FormRequest;

class DeleteAccountRequest extends FormRequest
{
    /** Restaurantes y motoristas los da de baja el administrador. */
    public function authorize(): bool
    {
        return $this->user()?->hasRole(UserRole::Client) ?? false;
    }

    /** @return array<string, array<int, string>> */
    public function rules(): array
    {
        return ['password' => ['required', 'string']];
    }

    /** @return array<string, string> */
    public function messages(): array
    {
        return ['password.required' => 'Escribí tu contraseña.'];
    }
}
