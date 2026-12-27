<?php

namespace App\Http\Controllers\Api;

use App\Enums\UserRole;
use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\DeleteAccountRequest;
use App\Http\Requests\Auth\LoginRequest;
use App\Http\Requests\Auth\PasswordCodeRequest;
use App\Http\Requests\Auth\RegisterDeviceRequest;
use App\Http\Requests\Auth\RegisterRequest;
use App\Http\Requests\Auth\ResetPasswordRequest;
use App\Http\Requests\Auth\UpdateProfileRequest;
use App\Http\Resources\UserResource;
use App\Mail\PasswordCode;
use App\Models\User;
use App\Support\AccountEraser;
use App\Support\CourierAvailability;
use Illuminate\Support\Facades\Cache;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Validation\ValidationException;
use Laravel\Sanctum\PersonalAccessToken;

/**
 * Autenticacion de la API movil.
 *
 * Los 4 perfiles (cliente, restaurante, motorizado, admin) entran por el
 * mismo login: comparten credenciales y token; lo que cambia son permisos.
 */
class AuthController extends Controller
{
    private const CODE_MINUTES = 15;

    /** Intentos por código: con 6 números, adivinar tiene que ser imposible. */
    private const CODE_ATTEMPTS = 5;

    /**
     * POST /api/login
     *
     * Devuelve un token Bearer de Sanctum para usar en las siguientes
     * peticiones:  Authorization: Bearer <token>
     */
    public function login(LoginRequest $request): JsonResponse
    {
        $user = User::query()
            ->where('email', $request->validated('email'))
            ->first();

        // Mismo mensaje si el correo no existe o si la contrasena esta mal.
        // Si diferenciaramos, cualquiera podria descubrir que correos estan
        // registrados en ToroGo probando uno por uno (enumeracion de usuarios).
        //
        // El administrador entra solo por el panel, que pide el segundo paso:
        // aca no se le confirma ni que la clave sea la correcta.
        if (! $user || ! Hash::check($request->validated('password'), $user->password)
            || $user->hasRole(UserRole::Admin)) {
            throw ValidationException::withMessages([
                'email' => 'Las credenciales no coinciden.',
            ]);
        }

        // Va despues de validar la clave: asi no revela que correos existen.
        if (! $this->canEnter($user)) {
            throw ValidationException::withMessages([
                'email' => 'Tu cuenta está desactivada. Hablá con el administrador de ToroGo.',
            ]);
        }

        return $this->tokenResponse($user, $request->validated('device_name'));
    }

    /**
     * POST /api/register
     *
     * Registro de CLIENTES. Devuelve el token de una vez para que la app
     * no tenga que pedir el login despues (el AGENDS pide "Login/Registro
     * combinado").
     *
     * Restaurante, Motorizado y Admin NO pasan por aqui: los crea el
     * administrador desde el panel.
     */
    public function register(RegisterRequest $request): JsonResponse
    {
        $user = new User;

        // Asignamos campo por campo, nunca User::create($request->all()).
        // Asi es imposible que un campo que no esperamos se cuele.
        $user->name = $request->validated('name');
        $user->email = $request->validated('email');
        $user->password = $request->validated('password'); // el cast 'hashed' lo encripta

        // EL PUNTO CRITICO DE SEGURIDAD:
        // El perfil se fuerza aqui, en el servidor. Alguien puede mandar
        // {"role":"admin"} en el body y da igual: 'role' no esta en las
        // reglas de RegisterRequest ni en $fillable del modelo. Doble barrera.
        $user->role = UserRole::Client;

        $user->save();

        return $this->tokenResponse($user, $request->validated('device_name'), 201);
    }

    /**
     * POST /api/password/code
     *
     * Manda un código de 6 números al correo. Contesta lo mismo exista o no la
     * cuenta, y trabaja DESPUÉS de responder para que el tiempo no la delate.
     */
    public function sendPasswordCode(PasswordCodeRequest $request): JsonResponse
    {
        $email = $request->validated('email');

        defer(function () use ($email): void {
            $user = User::query()->where('email', $email)->first();

            // El administrador no recupera su clave por correo: es la llave de todo.
            if ($user === null || $user->hasRole(UserRole::Admin) || ! $this->canEnter($user)) {
                return;
            }

            $code = str_pad((string) random_int(0, 999999), 6, '0', STR_PAD_LEFT);
            DB::table('password_reset_tokens')->updateOrInsert(
                ['email' => $email],
                ['token' => $this->codeHash($code), 'created_at' => now()],
            );
            RateLimiter::clear($this->codeAttemptsKey($email));
            Mail::to($email)->send(new PasswordCode($code, self::CODE_MINUTES));
        });

        return response()->json([
            'message' => 'Si ese correo tiene una cuenta, te mandamos un código.',
        ]);
    }

    /**
     * POST /api/password/reset
     *
     * Cambia la contraseña con el código, cierra las otras sesiones y entra.
     */
    public function resetPassword(ResetPasswordRequest $request): JsonResponse
    {
        $email = $request->validated('email');

        // Se cuenta ANTES de comparar: así dos intentos a la vez no se cuelan.
        $attempt = RateLimiter::hit($this->codeAttemptsKey($email), self::CODE_MINUTES * 60);

        $user = $attempt > self::CODE_ATTEMPTS ? null : DB::transaction(function () use ($request, $email): ?User {
            // Borrar el código es lo que lo gasta: solo una petición lo logra.
            $used = DB::table('password_reset_tokens')
                ->where('email', $email)
                ->where('token', $this->codeHash($request->validated('code')))
                ->where('created_at', '>', now()->subMinutes(self::CODE_MINUTES))
                ->delete();
            $user = $used === 1 ? User::query()->where('email', $email)->first() : null;

            if ($user === null || ! $this->canEnter($user)) {
                return null;
            }

            $user->password = $request->validated('password');
            $user->save();
            $user->tokens()->delete();

            return $user;
        });

        if ($user === null) {
            throw ValidationException::withMessages([
                'code' => 'El código no es correcto o ya venció. Podés pedir otro.',
            ]);
        }

        return $this->tokenResponse($user, $request->validated('device_name'));
    }

    /**
     * GET /api/me
     *
     * Devuelve el usuario dueno del token enviado. La app lo usa al abrir
     * para saber si la sesion sigue viva, sin pedir la clave otra vez.
     */
    public function me(Request $request): UserResource
    {
        return new UserResource($request->user());
    }

    public function updateProfile(UpdateProfileRequest $request): UserResource
    {
        $user = $request->user();
        $user->name = $request->validated('name');
        $phone = $request->validated('phone');
        $user->phone = $phone === null ? null : preg_replace('/^\+503/', '', $phone);
        $user->save();

        return new UserResource($user);
    }

    /** POST /api/me/delete — El cliente elimina su cuenta, confirmando con su clave. */
    public function destroy(DeleteAccountRequest $request): JsonResponse
    {
        $user = $request->user();

        if (! Hash::check($request->validated('password'), $user->password)) {
            throw ValidationException::withMessages(['password' => 'Esa no es tu contraseña.']);
        }

        if (! AccountEraser::erase($user)) {
            return response()->json([
                'message' => 'Tenés un pedido en curso. Cuando termine, podés eliminar tu cuenta.',
            ], 409);
        }

        return response()->json(['message' => 'Tu cuenta se eliminó.']);
    }

    /**
     * PUT /api/device
     *
     * Guarda en ESTA sesión el teléfono al que se le avisa con la app cerrada.
     */
    public function registerDevice(RegisterDeviceRequest $request): JsonResponse
    {
        $session = $request->user()->currentAccessToken();
        $fid = $request->validated('fid');

        // Un teléfono es de una sola sesión: si cambió de cuenta, la anterior ya no avisa ahí.
        PersonalAccessToken::query()->where('fid', $fid)->whereKeyNot($session->id)
            ->update(['fid' => null]);
        $session->forceFill(['fid' => $fid])->save();

        return response()->json(['message' => 'Teléfono registrado.']);
    }

    /**
     * POST /api/logout
     *
     * Revoca SOLO el token con el que se hizo esta peticion: el usuario cierra
     * sesion en este telefono sin desconectar sus otros dispositivos.
     *
     * Para cerrar sesion en TODOS los dispositivos a la vez (por ejemplo,
     * cuando se da de baja a un motorizado) se usa:
     *     $user->tokens()->delete();
     * Eso es lo que va a hacer el panel de administracion mas adelante.
     */
    public function logout(Request $request): JsonResponse
    {
        // El "?->" cubre el caso de una sesion por cookie en vez de token:
        // ahi currentAccessToken() devuelve null y no hay token que borrar.
        $request->user()->currentAccessToken()?->delete();
        Cache::forget(CourierAvailability::key($request->user()->id));

        return response()->json([
            'message' => 'Sesion cerrada.',
        ]);
    }

    private function canEnter(User $user): bool
    {
        return $user->is_active
            && ! ($user->hasRole(UserRole::Restaurant) && $user->restaurant?->is_active === false);
    }

    /** Con la llave de la app: 6 números sin llave se adivinan desde una copia de la base. */
    private function codeHash(string $code): string
    {
        return hash_hmac('sha256', $code, (string) config('app.key'));
    }

    private function codeAttemptsKey(string $email): string
    {
        return 'password-code-attempts:'.$email;
    }

    /**
     * Emite el token y arma la respuesta que consumen las apps Flutter.
     *
     * Lo comparten login y register para que ambos devuelvan EXACTAMENTE
     * la misma forma de respuesta.
     *
     * La expiracion (7 dias) la aplica Sanctum desde config/sanctum.php.
     */
    private function tokenResponse(User $user, ?string $deviceName, int $status = 200): JsonResponse
    {
        $token = $user->createToken($deviceName ?? 'app-movil');

        return response()->json([
            'token' => $token->plainTextToken,
            'token_type' => 'Bearer',
            'expires_in_minutes' => (int) config('sanctum.expiration'),
            'user' => new UserResource($user),
        ], $status);
    }
}
