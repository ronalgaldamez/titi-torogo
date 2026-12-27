<?php

namespace App\Http\Controllers\Admin;

use App\Enums\UserRole;
use App\Http\Controllers\Controller;
use App\Mail\PasswordCode;
use App\Models\User;
use App\Support\TwoFactor;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Validation\ValidationException;
use Illuminate\View\View;

/**
 * «Olvidé mi contraseña» del administrador.
 *
 * El correo solo no alcanza: es la llave de todo. Pide también el código de la
 * app del teléfono (o uno de respaldo), y sin eso activo no manda nada.
 */
class PasswordController extends Controller
{
    private const MINUTES = 15;

    private const ATTEMPTS = 5;

    private const EMAIL = 'admin.reset_email';

    public function showForgot(): View
    {
        return view('admin.forgot');
    }

    public function sendCode(Request $request): RedirectResponse
    {
        $email = $request->validate(['email' => ['required', 'email']])['email'];

        // Después de responder: que el tiempo no delate si el correo es el del admin.
        defer(function () use ($email): void {
            $admin = $this->admin($email);
            if ($admin === null) {
                return;
            }

            $code = sprintf('%06d', random_int(0, 999999));
            DB::table('password_reset_tokens')->updateOrInsert(
                ['email' => $email],
                ['token' => $this->hash($code), 'created_at' => now()],
            );
            RateLimiter::clear($this->attemptsKey($email));
            Mail::to($email)->send(new PasswordCode($code, self::MINUTES));
        });
        $request->session()->put(self::EMAIL, $email);

        return redirect()->route('admin.password.reset');
    }

    public function showReset(Request $request): View|RedirectResponse
    {
        $email = $request->session()->get(self::EMAIL);

        return $email === null
            ? redirect()->route('admin.password.forgot')
            : view('admin.reset', ['email' => $email]);
    }

    public function reset(Request $request): RedirectResponse
    {
        $email = $request->session()->get(self::EMAIL);
        if ($email === null) {
            return redirect()->route('admin.password.forgot');
        }

        // Más de 72 letras bcrypt no las mira.
        $data = $request->validate([
            'mail_code' => ['required', 'digits:6'],
            'code' => ['required', 'string', 'max:20'],
            'password' => ['required', 'string', 'min:12', 'max:72', 'confirmed'],
        ], [
            'mail_code.digits' => 'El código del correo tiene 6 números.',
            'password.min' => 'La contraseña nueva tiene que tener 12 letras o más.',
            'password.max' => 'La contraseña nueva puede tener hasta 72 letras.',
            'password.confirmed' => 'Las dos contraseñas no son iguales.',
        ]);

        $wrong = ValidationException::withMessages([
            'code' => 'Uno de los dos códigos no es correcto o ya venció. Después de 5 intentos hay que pedir otro correo.',
        ]);

        // Se cuenta ANTES de comparar: así dos intentos a la vez no se cuelan.
        if (RateLimiter::hit($this->attemptsKey($email), self::MINUTES * 60) > self::ATTEMPTS) {
            throw $wrong;
        }

        // Al fallar se deshace todo: un código bueno no se gasta por otro malo.
        $admin = DB::transaction(function () use ($email, $data, $wrong): User {
            $admin = $this->admin($email) ?? throw $wrong;
            $used = DB::table('password_reset_tokens')
                ->where('email', $email)
                ->where('token', $this->hash($data['mail_code']))
                ->where('created_at', '>', now()->subMinutes(self::MINUTES))
                ->delete();
            if ($used !== 1 || ! TwoFactor::spend($admin, $data['code'])) {
                throw $wrong;
            }
            $admin->refresh()->replacePassword($data['password']);

            return $admin;
        });

        $request->session()->forget(self::EMAIL);
        Auth::login($admin);
        $request->session()->regenerate();

        return redirect()->route('admin.dashboard')
            ->with('status', 'Contraseña cambiada. Cerramos las demás sesiones.');
    }

    private function admin(string $email): ?User
    {
        return User::query()
            ->where('email', $email)
            ->where('role', UserRole::Admin)
            ->whereNotNull('two_factor_secret')
            ->first();
    }

    /** Distinto al de la app: así un código del panel no sirve en la API, que no pide el segundo paso. */
    private function hash(string $code): string
    {
        return hash_hmac('sha256', 'panel|'.$code, (string) config('app.key'));
    }

    private function attemptsKey(string $email): string
    {
        return 'admin-password-attempts:'.$email;
    }
}
