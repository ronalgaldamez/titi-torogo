<?php

namespace App\Http\Controllers\Admin;

use App\Enums\UserRole;
use App\Http\Controllers\Controller;
use App\Models\User;
use App\Support\TwoFactor;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Validation\ValidationException;
use Illuminate\View\View;

/**
 * El login del panel de administracion.
 *
 * Es un login de SESION (cookie), distinto del de la app movil, que usa un
 * token Bearer de Sanctum. Los dos leen la MISMA tabla de usuarios: lo que
 * cambia es como se mantiene la sesion, y que este panel solo deja pasar al
 * administrador.
 */
class AuthController extends Controller
{
    /** Quien ya puso bien la contraseña y le falta el código. */
    private const PENDING = 'admin.login';

    public function showLogin(): View
    {
        return view('admin.login');
    }

    public function login(Request $request): RedirectResponse
    {
        $credentials = $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required', 'string'],
        ]);

        if (! Auth::validate($credentials)) {
            // El mismo mensaje para correo inexistente y para contrasena mala,
            // igual que en la API: si diferenciaramos, cualquiera podria
            // averiguar que correos existen probando uno por uno.
            throw ValidationException::withMessages([
                'email' => 'Las credenciales no coinciden.',
            ]);
        }

        // La contrasena esta bien; ahora se revisa el PERFIL, antes de abrir la
        // sesion.
        $user = Auth::getLastAttempted();
        if (! $user->hasRole(UserRole::Admin)) {
            throw ValidationException::withMessages([
                'email' => 'Esta cuenta no es de administrador.',
            ]);
        }

        if ($user->two_factor_secret !== null) {
            $request->session()->put(self::PENDING, [
                'id' => $user->id,
                'remember' => $request->boolean('remember'),
                'until' => now()->addMinutes(10)->timestamp,
            ]);

            return redirect()->route('login.code');
        }

        return $this->enter($request, $user, $request->boolean('remember'));
    }

    public function showCode(Request $request): View|RedirectResponse
    {
        return $this->pending($request) ? view('admin.login-code') : redirect()->route('login');
    }

    /** El segundo paso: el código de la app o uno de respaldo. */
    public function code(Request $request): RedirectResponse
    {
        $code = $request->validate(['code' => ['required', 'string', 'max:20']])['code'];
        $pending = $this->pending($request);
        if ($pending === null) {
            return redirect()->route('login')->withErrors(['email' => 'Pasó mucho tiempo. Entrá otra vez.']);
        }

        $user = User::query()->findOrFail($pending['id']);
        if (! TwoFactor::spend($user, $code)) {
            throw ValidationException::withMessages(['code' => TwoFactor::WRONG_CODE]);
        }

        return $this->enter($request, $user, $pending['remember']);
    }

    /** @return array{id: int, remember: bool, until: int}|null */
    private function pending(Request $request): ?array
    {
        $pending = $request->session()->get(self::PENDING);

        return $pending !== null && $pending['until'] > now()->timestamp ? $pending : null;
    }

    private function enter(Request $request, User $user, bool $remember): RedirectResponse
    {
        $request->session()->forget(self::PENDING);
        Auth::login($user, $remember);

        // Regenerar el id de sesion al entrar evita la fijacion de sesion: si
        // alguien consiguio el id antes de entrar, el viejo ya no sirve.
        $request->session()->regenerate();

        return redirect()->intended(route('admin.dashboard'));
    }

    public function logout(Request $request): RedirectResponse
    {
        Auth::logout();

        $request->session()->invalidate();
        $request->session()->regenerateToken();

        return redirect()->route('login');
    }
}
