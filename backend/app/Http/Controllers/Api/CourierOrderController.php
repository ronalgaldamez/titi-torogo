<?php

namespace App\Http\Controllers\Api;

use App\Enums\OrderStatus;
use App\Enums\UserRole;
use App\Events\OrderUpdated;
use App\Http\Controllers\Controller;
use App\Http\Requests\UpdateAvailabilityRequest;
use App\Http\Requests\UpdateOrderStatusRequest;
use App\Http\Resources\AvailableOrderResource;
use App\Http\Resources\OrderResource;
use App\Http\Resources\UserResource;
use App\Models\CashSettlement;
use App\Models\Order;
use App\Models\User;
use App\Support\CourierAvailability;
use App\Support\Geometry;
use App\Support\Money;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Validation\ValidationException;

/**
 * Los pedidos vistos por el motorizado.
 *
 * El motorizado no "tiene" pedidos hasta que los toma: su relacion es
 * courier_id, que arranca en null. Eso es lo que hace que dos motorizados
 * puedan ver la misma lista de disponibles sin pisarse.
 */
class CourierOrderController extends Controller
{
    /**
     * Radio de busqueda por defecto, en kilometros. La biblia dice 5 km.
     */
    private const DEFAULT_RADIUS_KM = CourierAvailability::RADIUS_KM;

    /**
     * PATCH /api/courier/availability
     *
     * "Disponible / No disponible".
     */
    public function updateAvailability(UpdateAvailabilityRequest $request): JsonResponse
    {
        return DB::transaction(function () use ($request) {
            $user = User::query()->lockForUpdate()->findOrFail($request->user()->id);
            $user->is_available = $request->validated('is_available');
            $user->save();
            Cache::forget(CourierAvailability::key($user->id));

            return response()->json([
                'user' => new UserResource($user),
            ]);
        });
    }

    /** Pedidos cerrados asociados al motorizado, por fecha de cierre. */
    public function history(Request $request): JsonResponse
    {
        $data = $request->validate([
            'period' => ['sometimes', 'in:today,week,month'],
            'status' => ['sometimes', 'in:all,delivered,cancelled'],
            'page' => ['sometimes', 'integer', 'min:1'],
        ]);
        $today = now(config('app.timezone'))->startOfDay();
        $start = match ($data['period'] ?? 'today') {
            'week' => $today->copy()->subDays(6),
            'month' => $today->copy()->startOfMonth(),
            default => $today->copy(),
        };
        $query = $request->user()->courierOrders()
            ->whereIn('status', [OrderStatus::Delivered->value, OrderStatus::Cancelled->value])
            ->whereRaw('COALESCE(delivered_at, cancelled_at) >= ?', [$start])
            ->whereRaw('COALESCE(delivered_at, cancelled_at) < ?', [$today->copy()->addDay()]);
        $totals = (clone $query)->where('status', OrderStatus::Delivered->value)
            ->selectRaw('COUNT(*) AS deliveries, COALESCE(SUM(courier_fee + tip_amount), 0) AS earnings')->first();
        if (($data['status'] ?? 'all') !== 'all') {
            $query->where('status', $data['status']);
        }
        $page = $query->with(['items', 'restaurant'])
            ->orderByRaw('COALESCE(delivered_at, cancelled_at) DESC')
            ->orderByDesc('id')->paginate(20);

        return response()->json([
            'orders' => OrderResource::collection($page->items()),
            'next_page' => $page->hasMorePages() ? $page->currentPage() + 1 : null,
            'summary' => [
                'deliveries' => (int) $totals->deliveries,
                'earnings' => Money::add((string) $totals->earnings),
            ],
            'from' => $start->toDateString(), 'to' => $today->toDateString(),
        ]);
    }

    /** Resumen del día según la zona horaria de la aplicación. */
    public function summary(Request $request): JsonResponse
    {
        $start = now(config('app.timezone'))->startOfDay();
        $totals = $request->user()->courierOrders()
            ->where('status', OrderStatus::Delivered->value)
            ->where('delivered_at', '>=', $start)
            ->where('delivered_at', '<', $start->copy()->addDay())
            ->selectRaw('COUNT(*) AS deliveries, COALESCE(SUM(courier_fee + tip_amount), 0) AS earnings')
            ->first();

        return response()->json([
            'date' => $start->toDateString(),
            'deliveries' => (int) $totals->deliveries,
            'earnings' => Money::add((string) $totals->earnings),
            'cash_to_deliver' => CashSettlement::owedBy($request->user()),
        ]);
    }

    /**
     * GET /api/courier/orders
     *
     * Los pedidos que YO llevo, en curso por defecto. Es la pantalla de
     * tracking activo.
     */
    public function index(Request $request): JsonResponse
    {
        $query = $request->user()->courierOrders()
            ->with(['items', 'restaurant'])
            ->withUnreadMessages($request->user())
            ->latest();

        $requested = $request->query('status');

        if (is_string($requested) && $requested !== '') {
            $status = OrderStatus::tryFrom($requested);

            if ($status === null) {
                throw ValidationException::withMessages([
                    'status' => 'Ese estado no existe.',
                ]);
            }

            $query->where('status', $status->value);
        } else {
            $query->whereNotIn('status', OrderStatus::finalValues());
        }

        return response()->json([
            'orders' => OrderResource::collection($query->get()),
        ]);
    }

    /**
     * GET /api/courier/orders/available?latitude=..&longitude=..
     *
     * Los pedidos listos para recoger y SIN repartidor, a menos de 5 km del
     * motorizado (o del radio que pida), del mas cercano al mas lejano.
     */
    public function available(Request $request): JsonResponse
    {
        $request->validate([
            'latitude' => ['required', 'numeric', 'between:-90,90'],
            'longitude' => ['required', 'numeric', 'between:-180,180'],
            'radius_km' => ['sometimes', 'numeric', 'min:1', 'max:50'],
        ]);

        $latitude = (float) $request->query('latitude');
        $longitude = (float) $request->query('longitude');

        // La biblia dice "radio configurable, ej: 5 km": el 5 es el default,
        // no una jaula.
        $radius = (float) ($request->query('radius_km') ?? self::DEFAULT_RADIUS_KM);

        $orders = Order::query()
            // "Listo para recoger" y sin repartidor: esas dos condiciones
            // juntas son la definicion de "disponible".
            ->where('status', OrderStatus::Ready->value)
            ->whereNull('courier_id')
            ->where('user_id', '!=', $request->user()->id)
            ->with(['items', 'restaurant'])
            ->get();

        // La distancia se mide del MOTORIZADO al RESTAURANTE, no al cliente:
        // es a donde tiene que ir primero.
        foreach ($orders as $order) {
            $order->setAttribute('distance_km', Geometry::distanceKm(
                $latitude,
                $longitude,
                $order->restaurant->latitude,
                $order->restaurant->longitude,
            ));
        }

        // Se filtra en PHP, igual que las zonas del Home. Hoy sobran pedidos
        // para que esto importe; con muchos, se resuelve con PostGIS, que es
        // la misma nota que ya esta en RestaurantController.
        $nearby = $orders
            ->filter(fn (Order $order): bool => $order->distance_km <= $radius)
            ->sortBy('distance_km')
            ->values();

        return response()->json([
            'orders' => AvailableOrderResource::collection($nearby),
        ]);
    }

    /**
     * POST /api/courier/orders/{order}/take
     *
     * El motorizado TOMA el pedido. Es la operacion mas delicada del flujo:
     * dos motorizados pueden tocar "tomar" en el mismo segundo.
     */
    public function take(Request $request, int $order): JsonResponse
    {
        return DB::transaction(function () use ($request, $order) {
            // El mismo candado que cambios de estado y acciones del administrador.
            $model = Order::query()->lockForUpdate()->findOrFail($order);
            if ($model->courier_id === $request->user()->id && $model->status->isActive()) {
                return response()->json([
                    'order' => new OrderResource($model->load(['items', 'restaurant', 'courier'])),
                ]);
            }
            if ($model->status !== OrderStatus::Ready || $model->courier_id !== null) {
                throw ValidationException::withMessages([
                    'order' => 'Ese pedido ya no está disponible.',
                ]);
            }
            if ($model->user_id === $request->user()->id) {
                throw ValidationException::withMessages([
                    'order' => 'No podés repartir un pedido que hiciste.',
                ]);
            }
            // La misma fila se bloquea también al asignar desde el administrador.
            $courier = User::query()->lockForUpdate()->findOrFail($request->user()->id);
            abort_unless($courier->is_active && $courier->hasRole(UserRole::Courier), 403, 'Tu cuenta de motorizado no está activa.');
            if ($courier->hasActiveDelivery()) {
                throw ValidationException::withMessages([
                    'order' => 'Terminá tu entrega actual antes de tomar otro pedido.',
                ]);
            }
            $model->courier_id = $courier->id;
            $model->save();

            // Avisa al cliente QUIEN le va a llevar el pedido.
            //
            // OJO: aca el ESTADO no cambio (sigue en "listo para recoger"), lo que
            // cambio es el motorizado. Se avisa igual a proposito: para el cliente
            // "ya se quien lo trae" es justo el dato que estaba esperando.
            //
            // El estado de antes es el mismo de ahora, y se manda tal cual: no es
            // un cambio de estado, y la app lo distingue comparando los dos.
            DB::afterCommit(fn () => OrderUpdated::announce($model, $model->status->value));

            return response()->json([
                'order' => new OrderResource($model->load(['items', 'restaurant', 'courier'])),
            ]);
        });
    }

    /**
     * PATCH /api/courier/orders/{order}
     *
     * Recogido y entregado.
     */
    public function updateStatus(UpdateOrderStatusRequest $request, int $order): JsonResponse
    {
        return DB::transaction(function () use ($request, $order) {
            // Sobre la relacion del motorizado: el pedido de otro responde 404.
            $model = $request->user()->courierOrders()->lockForUpdate()->findOrFail($order);

            $status = OrderStatus::from($request->validated('status'));

            // "Aceptado" o "listo para recoger" son del restaurante, aunque la
            // transicion sea legal desde donde esta.
            if (! $status->isCourierAction()) {
                throw ValidationException::withMessages([
                    'status' => 'Esa acción no le corresponde al motorizado.',
                ]);
            }

            // El estado viejo, antes de que moveTo lo pise: es lo que el aviso de
            // tiempo real necesita para decir de donde a donde se movio.
            // Repetir el mismo paso confirma lo guardado sin cambiar horas ni avisar.
            if ($model->status === $status) {
                return response()->json([
                    'order' => new OrderResource($model->load(['items', 'restaurant'])),
                ]);
            }

            // shortcut: los pedidos anteriores a la migración no tienen PIN y conservan su flujo hasta cerrarse.
            if ($status === OrderStatus::PickedUp && $model->status === OrderStatus::Ready && $model->getRawOriginal('pickup_pin') !== null) {
                $key = 'pickup-pin:'.$model->id;
                if (RateLimiter::tooManyAttempts($key, 5)) {
                    $seconds = RateLimiter::availableIn($key);

                    return response()->json(['message' => "Demasiados intentos. Volvé a intentar en {$seconds} segundos."], 429)
                        ->header('Retry-After', (string) $seconds);
                }

                $pin = $request->validated('pickup_pin');
                if (! is_string($pin) || ! hash_equals($model->pickup_pin, $pin)) {
                    RateLimiter::hit($key, 300);

                    return response()->json(['message' => 'PIN de recogida incorrecto. Pedile al restaurante el código de este pedido.'], 422);
                }

                RateLimiter::clear($key);
            }

            // shortcut: los pedidos anteriores a la migración terminan con el flujo previo.
            if ($status === OrderStatus::Delivered && $model->status === OrderStatus::PickedUp && $model->getRawOriginal('delivery_pin') !== null) {
                $key = 'delivery-pin:'.$model->id;
                if (RateLimiter::tooManyAttempts($key, 5)) {
                    $seconds = RateLimiter::availableIn($key);

                    return response()->json(['message' => "Demasiados intentos. Volvé a intentar en {$seconds} segundos."], 429)
                        ->header('Retry-After', (string) $seconds);
                }

                $pin = $request->validated('delivery_pin');
                if (! is_string($pin) || ! hash_equals($model->delivery_pin, $pin)) {
                    RateLimiter::hit($key, 300);

                    return response()->json(['message' => 'PIN de entrega incorrecto. Pedile al cliente el código de este pedido.'], 422);
                }
            }

            $previous = $model->status->value;

            if (! $model->moveTo($status)) {
                throw ValidationException::withMessages([
                    'status' => "No se puede pasar de «{$model->status->label()}» a «{$status->label()}».",
                ]);
            }

            $model->save();

            // Avisa por WebSocket solo despues de confirmar la transaccion.
            DB::afterCommit(fn () => OrderUpdated::announce($model, $previous));

            return response()->json([
                'order' => new OrderResource($model->load(['items', 'restaurant'])),
            ]);
        });
    }
}
