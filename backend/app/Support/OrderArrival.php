<?php

namespace App\Support;

use App\Enums\OrderStatus;
use App\Enums\Vehicle;
use App\Models\Order;
use App\Models\Restaurant;

/** Entre qué horas llega un pedido, más o menos. */
class OrderArrival
{
    // shortcut: línea recta y velocidad promedio, sin calles ni tráfico; pasar a
    // un servicio de rutas cuando las entregas reales muestren que se queda corto.
    private const ROAD_FACTOR = 1.4;

    private const KM_PER_HOUR = 25;

    private const BICYCLE_KM_PER_HOUR = 12;

    /** Lo que puede tardar un motorista en tomar la comida lista y llegar por ella. */
    private const PICKUP_MINUTES = 10;

    /** Parqueo, buscar la casa, un semáforo. */
    private const MARGIN_MINUTES = 5;

    /**
     * Antes de pedir: en cuántos minutos llegaría si lo aceptan ya, de 5 en 5
     * hacia arriba. Con los mismos tiempos que la hora del seguimiento.
     *
     * @return array{from: int, to: int}
     */
    public static function minutes(Restaurant $restaurant, float $km): array
    {
        $ride = self::rideMinutes($km, self::KM_PER_HOUR);
        $round = fn (float $minutes): int => (int) ceil($minutes / 5) * 5;

        return [
            'from' => $round($restaurant->estimatedPreparationMinimumMinutes() + $ride),
            'to' => $round($restaurant->estimatedDeliveryMinutes() + self::PICKUP_MINUTES + $ride * 1.5 + self::MARGIN_MINUTES),
        ];
    }

    private static function rideMinutes(float $km, int $speed): float
    {
        return $km * self::ROAD_FACTOR / $speed * 60;
    }

    /**
     * Null cuando no se puede decir algo honesto: nadie aceptó, no hay
     * motorista, o ya se pasó la hora calculada.
     *
     * @return array{from: string, to: string}|null
     */
    public static function window(Order $order): ?array
    {
        $shop = [$order->restaurant->latitude, $order->restaurant->longitude];
        $home = [$order->delivery_latitude, $order->delivery_longitude];
        $location = $order->courierLocation();
        $courier = $location === null ? null : [$location['latitude'], $location['longitude']];

        // Entre qué horas sale el último viaje, y por dónde pasa.
        [$earliest, $latest, $stops] = match (true) {
            in_array($order->status, [OrderStatus::Accepted, OrderStatus::Preparing], true) => [
                // Si ya debería estar lista y sigue en cocina, sale de ahora en adelante.
                $order->accepted_at?->copy()
                    ->addMinutes($order->restaurant->estimatedPreparationMinimumMinutes())->max(now()),
                $order->accepted_at?->copy()
                    ->addMinutes($order->restaurant->estimatedDeliveryMinutes() + self::PICKUP_MINUTES),
                [$shop, $home],
            ],
            $order->status === OrderStatus::Ready && $courier !== null => [now(), now(), [$courier, $shop, $home]],
            $order->status === OrderStatus::PickedUp && $courier !== null => [now(), now(), [$courier, $home]],
            $order->status === OrderStatus::PickedUp => [$order->picked_up_at, $order->picked_up_at, [$shop, $home]],
            default => [null, null, []],
        };
        if ($earliest === null || $earliest->gt($latest)) {
            return null;
        }

        $km = 0;
        for ($i = 1; $i < count($stops); $i++) {
            $km += Geometry::distanceKm(...$stops[$i - 1], ...$stops[$i]);
        }
        $speed = $order->courier?->vehicle === Vehicle::Bicycle->value ? self::BICYCLE_KM_PER_HOUR : self::KM_PER_HOUR;
        $ride = self::rideMinutes($km, $speed);
        $to = $latest->copy()->addSeconds((int) round(($ride * 1.5 + self::MARGIN_MINUTES) * 60));

        return $to->isPast() ? null : [
            'from' => $earliest->copy()->addSeconds((int) round($ride * 60))->toIso8601String(),
            'to' => $to->toIso8601String(),
        ];
    }
}
