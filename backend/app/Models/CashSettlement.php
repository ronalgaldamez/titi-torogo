<?php

namespace App\Models;

use App\Enums\OrderStatus;
use App\Support\Money;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Facades\DB;

/**
 * Efectivo que ya cambió de manos: un motorista lo entregó o un local lo cobró.
 *
 * Los montos salen siempre de lo que quedó copiado en cada pedido. El motorista
 * se queda con su tarifa y la propina; todo lo demás lo entrega.
 */
class CashSettlement extends Model
{
    public const COURIER_OWES = 'total - courier_fee - tip_amount';

    /** Si el local regala el envío, esa diferencia sale de su parte. */
    public const RESTAURANT_GETS = 'total - courier_fee - tip_amount - platform_fee';

    protected $fillable = ['courier_id', 'restaurant_id', 'admin_id', 'amount'];

    protected function casts(): array
    {
        return ['amount' => 'decimal:2'];
    }

    public function courier(): BelongsTo
    {
        return $this->belongsTo(User::class, 'courier_id');
    }

    public function restaurant(): BelongsTo
    {
        return $this->belongsTo(Restaurant::class)->withTrashed();
    }

    /** Pedidos cuyo efectivo todavía anda un motorista. */
    public static function heldByCouriers(): Builder
    {
        return Order::query()->where('status', OrderStatus::Delivered->value)
            ->whereNotNull('courier_id')->whereNull('courier_settlement_id');
    }

    /** Pedidos cuyo efectivo ya llegó a ToroGo y falta pagarle al local. */
    public static function dueToRestaurants(): Builder
    {
        return Order::query()->whereNotNull('courier_settlement_id')->whereNull('restaurant_settlement_id');
    }

    /** Lo que ese motorista tiene que entregar ahora. */
    public static function owedBy(User $courier): string
    {
        return self::sum(self::heldByCouriers()->where('courier_id', $courier->id), self::COURIER_OWES);
    }

    /** Devuelve null, sin guardar nada, si el monto ya no es el que vio el administrador. */
    public static function receive(User $courier, string $amount, User $admin): ?self
    {
        return self::settle(
            self::heldByCouriers()->where('courier_id', $courier->id), self::COURIER_OWES,
            'courier_settlement_id', ['courier_id' => $courier->id], $amount, $admin,
        );
    }

    /** Igual que receive(), pero de ToroGo hacia el local. */
    public static function pay(Restaurant $restaurant, string $amount, User $admin): ?self
    {
        return self::settle(
            self::dueToRestaurants()->where('restaurant_id', $restaurant->id), self::RESTAURANT_GETS,
            'restaurant_settlement_id', ['restaurant_id' => $restaurant->id], $amount, $admin,
        );
    }

    private static function settle(
        Builder $orders, string $formula, string $column, array $who, string $amount, User $admin,
    ): ?self {
        return DB::transaction(function () use ($orders, $formula, $column, $who, $amount, $admin): ?self {
            // El candado hace que un segundo clic encuentre estos pedidos ya liquidados.
            $ids = $orders->orderBy('id')->lockForUpdate()->pluck('id');
            $total = self::sum(Order::query()->whereKey($ids), $formula);
            if (! Money::isPositive($total) || bccomp($total, $amount, 2) !== 0) {
                return null;
            }

            $settlement = self::create($who + ['admin_id' => $admin->id, 'amount' => $total]);
            Order::query()->whereKey($ids)->update([$column => $settlement->id]);

            return $settlement;
        });
    }

    private static function sum(Builder $orders, string $formula): string
    {
        return Money::add((string) $orders->selectRaw("COALESCE(SUM({$formula}), 0) AS amount")->value('amount'));
    }
}
