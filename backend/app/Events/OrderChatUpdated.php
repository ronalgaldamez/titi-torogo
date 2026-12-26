<?php

namespace App\Events;

use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcastNow;
use Illuminate\Foundation\Events\Dispatchable;

/** Hay un mensaje nuevo o leído. El texto nunca viaja aquí: el restaurante también puede oír este canal. */
class OrderChatUpdated implements ShouldBroadcastNow
{
    use Dispatchable;

    public function __construct(public readonly int $orderId) {}

    public static function announce(int $orderId): void
    {
        // El mensaje ya está guardado cuando se publica el aviso.
        rescue(fn () => self::dispatch($orderId));
    }

    public function broadcastOn(): array
    {
        return [new PrivateChannel('orders.'.$this->orderId)];
    }

    /** El mismo nombre que ya escucha la app en el canal del pedido. */
    public function broadcastAs(): string
    {
        return 'order.updated';
    }

    public function broadcastWith(): array
    {
        return ['order_id' => $this->orderId];
    }
}
