<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Support\TwoFactor;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;
use Illuminate\View\View;

/** Seguridad: activar la app de códigos o cambiarla de teléfono. */
class TwoFactorController extends Controller
{
    private const NEW_SECRET = 'admin.new_secret';

    public function index(Request $request): View
    {
        $user = $request->user();
        if ($user->two_factor_secret !== null) {
            return view('admin.security.index', ['left' => count($user->two_factor_recovery_codes)]);
        }

        // Se guarda hasta activarla: si recarga, el dibujo que ya escaneó sigue valiendo.
        $secret = $request->session()->has(self::NEW_SECRET)
            ? decrypt($request->session()->get(self::NEW_SECRET))
            : TwoFactor::newSecret();
        $request->session()->put(self::NEW_SECRET, encrypt($secret));

        return view('admin.security.index', ['secret' => $secret, 'qr' => TwoFactor::qr($user, $secret)]);
    }

    public function store(Request $request): View|RedirectResponse
    {
        $code = $request->validate(['code' => ['required', 'digits:6']])['code'];
        $secret = $request->session()->get(self::NEW_SECRET);
        if ($secret === null) {
            return redirect()->route('admin.security.index');
        }

        $codes = TwoFactor::enable($request->user(), decrypt($secret), $code);
        if ($codes === null) {
            throw ValidationException::withMessages(['code' => 'Ese código no es. Esperá el siguiente en la app y probá de nuevo.']);
        }
        $request->session()->forget(self::NEW_SECRET);

        // Se muestran en esta misma respuesta para no dejarlos guardados en la sesión.
        return view('admin.security.index', ['codes' => $codes]);
    }

    public function destroy(Request $request): RedirectResponse
    {
        $user = $request->user();
        $code = $request->validate(['code' => ['required', 'string', 'max:20']])['code'];
        if (! TwoFactor::spend($user, $code)) {
            throw ValidationException::withMessages(['code' => TwoFactor::WRONG_CODE]);
        }
        $user->clearTwoFactor();

        return redirect()->route('admin.security.index')
            ->with('status', 'Listo. Ahora escaneá el dibujo con el teléfono nuevo.');
    }
}
