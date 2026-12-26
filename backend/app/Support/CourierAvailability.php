<?php

namespace App\Support;

use App\Enums\OrderStatus;
use App\Enums\UserRole;
use App\Models\Order;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Cache;

class CourierAvailability
{
    public const RADIUS_KM = 5.0;

    public static function key(int $userId): string
    {
        return "courier-presence:{$userId}";
    }

    /**
     * ¿Alcanza un motorista para un pedido más de ese restaurante?
     *
     * Cada pedido sin motorista ya cuenta con uno de los libres. Se llama dentro
     * de la transacción que crea el pedido: el candado sobre los motoristas evita
     * que dos clientes a la vez cuenten con el mismo.
     */
    public static function hasRoom(Restaurant $restaurant, int $customerId): bool
    {
        User::query()->whereKey(self::nearbyIds($restaurant, $customerId))->orderBy('id')->lockForUpdate()->get(['id']);

        $free = self::nearbyIds($restaurant, $customerId);
        if ($free === []) {
            return false;
        }

        // shortcut: cuenta los pedidos de los locales a 5 km, sin emparejar cada uno con su motorista; revisar al abrir otra ciudad cercana.
        $waiting = Order::query()->with('restaurant')->whereNull('courier_id')
            ->whereNotIn('status', OrderStatus::finalValues())
            // Uno que el local olvidó cerrar no debe ocupar a un motorista para siempre.
            ->where('created_at', '>', now()->subHours(3))
            ->get()
            ->filter(fn (Order $order) => $order->restaurant !== null && Geometry::distanceKm(
                $restaurant->latitude, $restaurant->longitude,
                $order->restaurant->latitude, $order->restaurant->longitude,
            ) <= self::RADIUS_KM)
            ->count();

        return $waiting < count($free);
    }

    /**
     * Los motoristas que hoy podrían tomar un pedido de ese restaurante.
     *
     * @return array<int, int>
     */
    public static function nearbyIds(Restaurant $restaurant, int $customerId): array
    {
        $ids = [];
        $couriers = User::query()
            ->where('role', UserRole::Courier->value)
            ->where('is_active', true)->where('is_available', true)
            ->whereKeyNot($customerId)
            ->whereDoesntHave('courierOrders', fn ($query) => $query
                ->whereNotIn('status', OrderStatus::finalValues()))
            ->get(['id']);

        // shortcut: se recorren los motoristas libres; usar un índice geográfico si crece la flota.
        foreach ($couriers as $courier) {
            $position = Cache::get(self::key($courier->id));
            if ($position !== null
                && Carbon::parse($position['received_at'])->gt(now()->subMinutes(2))
                && Carbon::parse($position['captured_at'])->gt(now()->subMinutes(2))
                && Geometry::distanceKm(
                    $restaurant->latitude, $restaurant->longitude,
                    $position['latitude'], $position['longitude'],
                ) <= self::RADIUS_KM) {
                $ids[] = $courier->id;
            }
        }

        return $ids;
    }
}
