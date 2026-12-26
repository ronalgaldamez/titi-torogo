<?php

namespace App\Support;

use App\Enums\OrderStatus;
use App\Enums\UserRole;
use App\Jobs\SendPush;
use App\Models\Order;
use App\Models\User;
use Laravel\Sanctum\PersonalAccessToken;

/**
 * Decide a quién se le avisa de un pedido con la app cerrada.
 *
 * Los canales son los que crea la app en core/notifications.dart.
 */
class OrderPush
{
    private const RESTAURANT = 'torogo_pedidos_v1';

    private const COURIER = 'torogo_motorizado_v1';

    private const CLIENT = 'torogo_cliente_v1';

    public const CHAT = 'torogo_chat_v1';

    public static function send(Order $order, ?string $previousStatus): void
    {
        if (! config('services.fcm.credentials')) {
            return;
        }

        if ($previousStatus !== $order->status->value) {
            self::statusChanged($order, $previousStatus);
        }

        // El administrador se lo quitó: que no siga viaje.
        $before = $order->getPrevious()['courier_id'] ?? null;
        if ($before !== null) {
            self::notify(
                [$before], $order, self::COURIER,
                "Ya no llevás el pedido #{$order->id}", "{$order->restaurant->name} · Lo cambió ToroGo.", 1800, true,
            );
        }

        if ($order->status === OrderStatus::Ready && $order->courier_id === null) {
            self::notify(
                array_values(array_diff(CourierAvailability::nearbyIds($order->restaurant, $order->user_id), [$before])),
                $order, self::COURIER,
                "Pedido disponible #{$order->id}", "{$order->restaurant->name} · \${$order->total}", 300,
            );
        } elseif ($order->wasChanged('courier_id') && $order->courier_id !== null
            && auth()->id() !== $order->courier_id) { // Quien lo tomó por su cuenta ya lo sabe.
            self::notify(
                [$order->courier_id], $order, self::COURIER,
                "Te asignaron el pedido #{$order->id}", $order->restaurant->name, 1800, true,
            );
        }
    }

    /** La comida está lista y nadie la ha tomado: ver Order::COURIER_WAIT_SECONDS. */
    public static function courierWait(Order $order): void
    {
        if (! config('services.fcm.credentials')) {
            return;
        }

        if ($order->courier_wait_step === 1) {
            self::notify(
                CourierAvailability::nearbyIds($order->restaurant, $order->user_id), $order, self::COURIER,
                "Sigue disponible el pedido #{$order->id}", "{$order->restaurant->name} · \${$order->total}", 300, true,
            );
        } elseif ($order->courier_wait_step === 2) {
            self::notify(
                [$order->user_id], $order, self::CLIENT,
                'Seguimos buscando motorista', 'Tu comida está lista. Si en 5 minutos nadie la toma, podés cancelar.', 300, true,
            );
        }
    }

    /** Un mensaje nuevo del chat. Lo que dice no viaja: se vería con el teléfono bloqueado. */
    public static function message(Order $order, int $recipientId): void
    {
        if (config('services.fcm.credentials')) {
            self::notify(
                [$recipientId], $order, self::CHAT,
                'Mensaje nuevo', "Te escribieron por el pedido #{$order->id}.", 1800, true,
            );
        }
    }

    private static function statusChanged(Order $order, ?string $previousStatus): void
    {
        $name = $order->restaurant->name;

        if ($order->status === OrderStatus::Pending) {
            $units = (int) $order->items()->sum('quantity');
            self::notify(
                [$order->restaurant->user_id], $order, self::RESTAURANT,
                "Pedido nuevo #{$order->id}",
                ($units === 1 ? '1 plato' : "{$units} platos")." · \${$order->subtotal}",
                300, // Lo que tarda en vencer.
            );

            return;
        }

        if ($order->cancellation_reason === Order::CANCELLED_BY_CUSTOMER) {
            return;
        }

        // Ya estaba aceptado: se avisa también a quien lo cocina o lo lleva.
        $late = $order->cancellation_reason === Order::CANCELLED_WITHOUT_COURIER;
        if ($order->status === OrderStatus::Cancelled && ($late || $order->cancellation_reason === null)) {
            $title = "Se canceló el pedido #{$order->id}";
            if ($previousStatus !== OrderStatus::PickedUp->value) {
                $what = $previousStatus === OrderStatus::Ready->value ? 'Ya no hay que entregarlo.' : 'No lo preparés.';
                self::notify([$order->restaurant->user_id], $order, self::RESTAURANT, $title, $what, 1800, true);
            }
            if ($order->courier_id !== null) {
                self::notify([$order->courier_id], $order, self::COURIER, $title, "Era de {$name}. No sigás la entrega.", 1800, true);
            }
        }

        if ($late) {
            return; // Lo canceló el cliente.
        }

        $message = match ($order->status) {
            OrderStatus::Accepted => ['Aceptaron tu pedido', "{$name} ya tiene tu pedido #{$order->id}."],
            OrderStatus::PickedUp => ['Tu pedido va en camino', "Ya recogieron tu pedido de {$name}."],
            OrderStatus::Rejected => ['No pudieron tomar tu pedido', "{$name} rechazó tu pedido #{$order->id}."],
            OrderStatus::Cancelled => [
                'Tu pedido se canceló',
                $order->cancellation_reason ?? "ToroGo canceló tu pedido de {$name}.",
            ],
            default => null,
        };

        if ($message !== null) {
            self::notify([$order->user_id], $order, self::CLIENT, $message[0], $message[1], 3600, true);
        }
    }

    /**
     * La sesión vence aunque se use a diario. Sin este aviso, un local con la app
     * cerrada dejaría de enterarse de los pedidos sin saberlo.
     */
    public static function warnExpiredSessions(): void
    {
        if (! config('services.fcm.credentials')) {
            return;
        }

        PersonalAccessToken::query()
            ->where('tokenable_type', (new User)->getMorphClass())
            ->whereIn('tokenable_id', User::query()->select('id')
                ->whereIn('role', [UserRole::Restaurant->value, UserRole::Courier->value]))
            ->whereNotNull('fid')
            ->where('created_at', '<=', now()->subMinutes(config('sanctum.expiration')))
            ->with('tokenable')
            ->eachById(function (PersonalAccessToken $session): void {
                SendPush::dispatch(
                    $session->fid, null,
                    $session->tokenable->hasRole(UserRole::Restaurant) ? self::RESTAURANT : self::COURIER,
                    'Tu sesión venció', 'Entrá de nuevo para seguir recibiendo pedidos.', now()->addDay()->getTimestamp(),
                );
                $session->forceFill(['fid' => null])->save(); // Se avisa una sola vez.
            });
    }

    /**
     * @param  array<int, int>  $userIds
     * @param  bool  $whenOpen  También con la app abierta. Los que ya suenan ahí por WebSocket no lo llevan.
     */
    private static function notify(
        array $userIds, Order $order, string $channel, string $title, string $body, int $seconds,
        bool $whenOpen = false,
    ): void {
        PersonalAccessToken::query()
            ->where('tokenable_type', (new User)->getMorphClass())
            ->whereIn('tokenable_id', $userIds)
            ->whereNotNull('fid')
            // Una sesión vencida sigue en la tabla hasta la limpieza diaria.
            ->where('created_at', '>', now()->subMinutes(config('sanctum.expiration')))
            ->pluck('fid')
            ->each(fn (string $fid) => SendPush::dispatch(
                $fid, $order->id, $channel, $title, $body, now()->addSeconds($seconds)->getTimestamp(), $whenOpen,
            ));
    }
}
