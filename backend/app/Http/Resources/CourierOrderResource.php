<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;

/** Se usa solo en la lista de pedidos del motorista asignado. */
class CourierOrderResource extends OrderResource
{
    public function toArray(Request $request): array
    {
        return [
            ...parent::toArray($request),
            // El teléfono solo mientras el pedido está activo: después ya no hay por qué llamar.
            'customer_phone' => $this->status->isActive() ? $this->user->phone : null,
        ];
    }
}
