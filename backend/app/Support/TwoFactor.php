<?php

namespace App\Support;

use App\Models\User;
use BaconQrCode\Renderer\Image\SvgImageBackEnd;
use BaconQrCode\Renderer\ImageRenderer;
use BaconQrCode\Renderer\RendererStyle\RendererStyle;
use BaconQrCode\Writer;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\Str;

/**
 * El segundo paso del administrador: la app de códigos del teléfono (TOTP,
 * RFC 6238) y los códigos de respaldo en papel.
 */
class TwoFactor
{
    public const WRONG_CODE = 'Ese código no es, o ya se usó. Si fallaste 5 veces, esperá 15 minutos.';

    private const ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

    private const ATTEMPTS = 5;

    private const RECOVERY_CODES = 8;

    public static function newSecret(): string
    {
        $secret = '';
        for ($i = 0; $i < 32; $i++) {
            $secret .= self::ALPHABET[random_int(0, 31)];
        }

        return $secret;
    }

    /** El código de 6 números que muestra la app en ese tramo de 30 segundos. */
    public static function code(string $secret, int $step): string
    {
        $bits = '';
        foreach (str_split($secret) as $letter) {
            $bits .= sprintf('%05b', strpos(self::ALPHABET, $letter));
        }
        $key = implode('', array_map(fn ($byte) => chr(bindec($byte)), str_split($bits, 8)));
        $hash = hash_hmac('sha1', pack('J', $step), $key, true);
        $number = unpack('N', $hash, ord($hash[19]) & 0xF)[1] & 0x7FFFFFFF;

        return sprintf('%06d', $number % 1_000_000);
    }

    /** El dibujo que se escanea con la app del teléfono. */
    public static function qr(User $user, string $secret): string
    {
        $uri = 'otpauth://totp/'.rawurlencode('ToroGo:'.$user->email).'?secret='.$secret.'&issuer=ToroGo';
        $svg = (new Writer(new ImageRenderer(new RendererStyle(200, 2), new SvgImageBackEnd)))->writeString($uri);

        return substr($svg, strpos($svg, '<svg'));
    }

    /**
     * Activa el segundo paso y devuelve los códigos de respaldo, que no se
     * vuelven a mostrar. null = el código no era, o ya estaba activo.
     *
     * @return list<string>|null
     */
    public static function enable(User $user, string $secret, string $code): ?array
    {
        return DB::transaction(function () use ($user, $secret, $code): ?array {
            $user = User::query()->lockForUpdate()->findOrFail($user->id);
            $step = self::matchingStep($secret, $code, 0);

            if ($user->two_factor_secret !== null || $step === null) {
                return null;
            }

            $codes = [];
            for ($i = 0; $i < self::RECOVERY_CODES; $i++) {
                $codes[] = sprintf('%05d-%05d', random_int(0, 99999), random_int(0, 99999));
            }
            $user->forceFill([
                'two_factor_secret' => $secret,
                'two_factor_recovery_codes' => $codes,
                'two_factor_step' => $step,
                // Lo que ya estaba abierto, como un teléfono perdido, tiene que pasar por el código.
                'remember_token' => Str::random(60),
            ])->save();
            $user->tokens()->delete();
            DB::table(config('session.table'))
                ->where('user_id', $user->id)->where('id', '!=', session()->getId())->delete();

            return $codes;
        });
    }

    /** Gasta un código de la app o uno de respaldo: cada uno sirve una vez. */
    public static function spend(User $user, string $input): bool
    {
        // Se cuenta ANTES de comparar: así dos intentos a la vez no se cuelan.
        $key = 'two-factor:'.$user->id;
        if (RateLimiter::hit($key, 15 * 60) > self::ATTEMPTS) {
            return false;
        }

        $valid = DB::transaction(function () use ($user, $input): bool {
            $user = User::query()->lockForUpdate()->findOrFail($user->id);
            if ($user->two_factor_secret === null) {
                return false;
            }

            $digits = preg_replace('/\D/', '', $input);
            $step = self::matchingStep($user->two_factor_secret, $digits, (int) $user->two_factor_step);
            if ($step !== null) {
                return $user->forceFill(['two_factor_step' => $step])->save();
            }

            $codes = $user->two_factor_recovery_codes;
            $left = array_values(array_filter($codes, fn ($code) => ! hash_equals(str_replace('-', '', $code), $digits)));

            return count($left) < count($codes)
                && $user->forceFill(['two_factor_recovery_codes' => $left])->save();
        });

        if ($valid) {
            RateLimiter::clear($key);
        }

        return $valid;
    }

    /** Se acepta un tramo antes y uno después, por si el reloj del teléfono anda corrido. */
    private static function matchingStep(string $secret, string $code, int $lastUsed): ?int
    {
        $now = intdiv(now()->timestamp, 30);
        foreach ([$now, $now - 1, $now + 1] as $step) {
            if ($step > $lastUsed && hash_equals(self::code($secret, $step), $code)) {
                return $step;
            }
        }

        return null;
    }
}
