<?php

namespace App\Http\Controllers\Api;

use App\Events\OrderChatUpdated;
use App\Http\Controllers\Controller;
use App\Http\Requests\StoreOrderMessageRequest;
use App\Http\Requests\StoreOrderReportRequest;
use App\Models\Order;
use App\Models\OrderMessage;
use App\Models\User;
use App\Support\OrderPush;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

/** El chat entre el cliente y el motorista asignado. Para cualquier otra cuenta, el pedido no existe. */
class OrderChatController extends Controller
{
    private const PAGE = 200;

    public function index(Request $request, int $order): JsonResponse
    {
        $model = $this->findOrder($request->user(), $order);

        // Abrir el chat es leerlo.
        $read = $model->chat()->where('sender_id', '!=', $request->user()->id)
            ->whereNull('read_at')->update(['read_at' => now()]);
        if ($read > 0) {
            OrderChatUpdated::announce($model->id);
        }

        return $this->conversation($request->user(), $model);
    }

    public function store(StoreOrderMessageRequest $request, int $order): JsonResponse
    {
        $user = $request->user();

        $model = DB::transaction(function () use ($request, $user, $order): Order {
            // El candado evita escribir en el mismo instante en que se entrega o se reasigna.
            $model = $this->findOrder($user, $order, lock: true);
            $key = $request->validated('idempotency_key');

            // Reintento de un mensaje que sí se guardó: se confirma aunque el chat ya haya cerrado.
            if ($model->chat()->where('sender_id', $user->id)->where('idempotency_key', $key)->exists()) {
                return $model;
            }
            abort_unless($model->chatIsOpen(), 409, 'Este chat ya se cerró.');

            $model->messages()->create([
                'courier_id' => $model->courier_id,
                'sender_id' => $user->id,
                'body' => $request->validated('body'),
                'idempotency_key' => $key,
            ]);
            DB::afterCommit(function () use ($user, $model): void {
                OrderChatUpdated::announce($model->id);
                rescue(fn () => OrderPush::message($model, $this->other($user, $model)->id));
            });

            return $model;
        });

        return $this->conversation($user, $model);
    }

    public function report(StoreOrderReportRequest $request, int $order): JsonResponse
    {
        $model = $this->findOrder($request->user(), $order);

        // Pudieron cambiar al motorista con el reporte abierto: vale quien lleva el pedido o quien ya chateó en él.
        $reported = (int) $request->validated('reported_id');
        $known = $reported === $this->other($request->user(), $model)->id
            || ($model->user_id === $request->user()->id && $model->messages()->where('courier_id', $reported)->exists());
        if (! $known) {
            throw ValidationException::withMessages([
                'reported_id' => 'Esa persona ya no está en este pedido. Escribile a soporte.',
            ]);
        }

        // Cada reporte se guarda aparte: el segundo puede ser más grave que el primero.
        $model->reports()->create([...$request->validated(), 'reporter_id' => $request->user()->id]);

        return response()->json(['message' => 'Recibimos tu reporte. Lo vamos a revisar.']);
    }

    private function findOrder(User $user, int $id, bool $lock = false): Order
    {
        return Order::query()
            ->whereNotNull('courier_id')
            ->where(fn ($query) => $query->where('user_id', $user->id)->orWhere('courier_id', $user->id))
            ->when($lock, fn ($query) => $query->lockForUpdate())
            ->findOrFail($id);
    }

    private function other(User $user, Order $order): User
    {
        return $order->user_id === $user->id ? $order->courier : $order->user;
    }

    private function conversation(User $user, Order $order): JsonResponse
    {
        $other = $this->other($user, $order);
        // Del cliente el motorista solo ve el primer nombre.
        $name = $other->id === $order->courier_id
            ? $other->name
            : ($other->is_active ? Str::before($other->name, ' ') : 'Cliente');

        return response()->json([
            'other_id' => $other->id,
            'other_name' => $name,
            'is_open' => $order->chatIsOpen(),
            'status_label' => $order->status->label(),
            'messages' => $order->chat()->latest('id')->limit(self::PAGE)->get()->reverse()->values()
                ->map(fn (OrderMessage $message) => [
                    'id' => $message->id,
                    'body' => $message->body,
                    'mine' => $message->sender_id === $user->id,
                    'read' => $message->read_at !== null,
                    'created_at' => $message->created_at->toIso8601String(),
                ]),
        ])->header('Cache-Control', 'private, no-store');
    }
}
