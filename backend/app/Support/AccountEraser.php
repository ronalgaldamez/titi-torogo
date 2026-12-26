<?php

namespace App\Support;

use App\Enums\OrderStatus;
use App\Models\OrderMessage;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Elimina la cuenta de un cliente sin descuadrar las cuentas de los negocios.
 *
 * La fila del usuario NO se borra: orders.user_id borra en cascada y se
 * perderían los pedidos de los restaurantes. Se vacía de datos personales.
 */
class AccountEraser
{
    private const DOMAIN = '@torogo.invalid';

    public static function isErased(User $user): bool
    {
        // Una cuenta activa con ese correo es alguien que lo escribio al registrarse.
        return ! $user->is_active && str_ends_with($user->email, self::DOMAIN);
    }

    /** Devuelve false, sin tocar nada, si tiene un pedido en curso. */
    public static function erase(User $user): bool
    {
        return DB::transaction(function () use ($user): bool {
            // El mismo candado que usa OrderController al crear un pedido.
            User::query()->lockForUpdate()->findOrFail($user->id);

            if ($user->orders()->whereNotIn('status', OrderStatus::finalValues())->exists()) {
                return false;
            }

            $user->orders()->withTrashed()->update([
                'delivery_address' => 'Dirección eliminada',
                'delivery_reference' => null,
                'delivery_latitude' => 0,
                'delivery_longitude' => 0,
                'notes' => null,
            ]);
            OrderMessage::query()->erasable()
                ->whereIn('order_id', $user->orders()->withTrashed()->select('id'))->delete();
            $user->addresses()->withTrashed()->forceDelete();
            DB::table('abandoned_order_attempts')->where('user_id', $user->id)->delete();
            DB::table('password_reset_tokens')->where('email', $user->email)->delete();
            $user->tokens()->delete();

            $user->forceFill([
                'name' => 'Cuenta eliminada',
                'email' => 'eliminada-'.$user->id.self::DOMAIN,
                'phone' => null,
                'password' => Str::random(40),
                'remember_token' => null,
                'is_active' => false,
            ])->save();

            return true;
        });
    }
}
