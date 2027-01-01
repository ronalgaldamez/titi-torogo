<?php

namespace App\Models;

use App\Enums\OrderStatus;
use App\Events\OrderUpdated;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;

/**
 * Un pedido.
 *
 * Guarda COPIAS de la direccion (y de cada plato, ver OrderItem). Es lo que
 * hace que el historial no se reescriba solo: si el cliente cambia su
 * direccion o el restaurante sube un precio, este pedido sigue contando lo
 * que paso de verdad ese dia.
 */
class Order extends Model
{
    use HasFactory, SoftDeletes;

    public const CANCELLED_BY_CUSTOMER = 'El cliente canceló el pedido.';

    public const CANCELLED_WITHOUT_COURIER = 'No encontramos motorista a tiempo.';

    /** El vuelto más grande que se le pide a un motorista. La app avisa con el mismo tope (Money.maxChange). */
    public const MAX_CHANGE = '50.00';

    /**
     * Lo que se espera a un motorista con la comida lista: a los 2½ minutos se
     * insiste a los motoristas, a los 5 se avisa al cliente y al panel, y a los
     * 10 el cliente ya puede cancelar.
     */
    public const COURIER_WAIT_SECONDS = [150, 300, 600];

    /** Minutos sin señal del motorista que lleva el pedido antes de avisar en el panel. */
    public const COURIER_SILENT_MINUTES = 5;

    protected $hidden = ['pickup_pin', 'delivery_pin'];

    protected static function booted(): void
    {
        static::creating(function (Order $order): void {
            $order->pickup_pin = str_pad((string) random_int(0, 999999), 6, '0', STR_PAD_LEFT);
            do {
                $order->delivery_pin = str_pad((string) random_int(0, 999999), 6, '0', STR_PAD_LEFT);
            } while ($order->delivery_pin === $order->pickup_pin);
        });

        // La espera arranca al quedar listo sin motorista, y de nuevo si se lo quitan.
        static::saving(function (Order $order): void {
            if ($order->status !== OrderStatus::Ready || $order->courier_id !== null) {
                $order->courier_wait_since = null;
                $order->courier_wait_step = 0;
            } else {
                $order->courier_wait_since ??= now();
            }
            // Un motorista recién puesto tiene sus minutos completos para dar señal.
            if ($order->isDirty('courier_id')) {
                $order->courier_seen_at = $order->courier_id === null ? null : now();
            }
        });
    }

    /**
     * @var list<string>
     */
    protected $fillable = [
        'notes',
    ];

    /*
     * Todo lo demas se asigna explicito, cada uno por su razon:
     *
     *   user_id         -> sale de la sesion
     *   restaurant_id   -> se valida contra el carrito
     *   courier_id      -> lo pone el motorizado al tomar el pedido
     *   status          -> solo se mueve por transiciones validas (moveTo)
     *   subtotal, total -> los CALCULA el servidor desde el catalogo
     *   payment_method  -> hoy siempre 'cash'
     *   *_at            -> las marca el cambio de estado
     *   idempotency_key -> la genera o la valida el servidor
     */

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'status' => OrderStatus::class,
            'pickup_pin' => 'encrypted',
            'delivery_pin' => 'encrypted',

            // decimal:2 -> el dinero viaja como TEXTO ("10.50"), nunca como
            // float. Las sumas se hacen con bcadd.
            'subtotal' => 'decimal:2',
            'delivery_fee' => 'decimal:2',
            'courier_fee' => 'decimal:2',
            'platform_fee' => 'decimal:2',
            'total' => 'decimal:2',
            'tip_amount' => 'decimal:2',
            'cash_with' => 'decimal:2',

            // Las coordenadas de la copia, para pintar el punto en el mapa.
            'delivery_latitude' => 'float',
            'delivery_longitude' => 'float',

            'accepted_at' => 'datetime',
            'acceptance_expires_at' => 'datetime',
            'courier_wait_since' => 'datetime',
            'courier_seen_at' => 'datetime',
            'ready_at' => 'datetime',
            'picked_up_at' => 'datetime',
            'delivered_at' => 'datetime',
            'cancelled_at' => 'datetime',
        ];
    }

    /**
     * El cliente que pidio.
     */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function restaurant(): BelongsTo
    {
        return $this->belongsTo(Restaurant::class);
    }

    /**
     * El motorizado que lo lleva. Null hasta que alguien lo tome.
     */
    public function courier(): BelongsTo
    {
        return $this->belongsTo(User::class, 'courier_id');
    }

    /** Hay un motorista moviéndose por este pedido. */
    public function hasCourierOnDuty(): bool
    {
        return $this->courier_id !== null
            && in_array($this->status, [OrderStatus::Ready, OrderStatus::PickedUp], true);
    }

    /** Los que lleva un motorista que dejó de mandar su ubicación. */
    public function scopeWithSilentCourier(Builder $query): void
    {
        $query->whereNotNull('courier_id')
            ->whereIn('status', [OrderStatus::Ready->value, OrderStatus::PickedUp->value])
            ->where('courier_seen_at', '<=', now()->subMinutes(self::COURIER_SILENT_MINUTES));
    }

    /**
     * La última ubicación del motorista, si es de hace menos de dos minutos.
     *
     * @return array{latitude: float, longitude: float, accuracy: float, captured_at: string, received_at: string}|null
     */
    public function courierLocation(): ?array
    {
        $location = $this->hasCourierOnDuty()
            ? Cache::get("courier-location:{$this->id}:{$this->courier_id}")
            : null;

        return $location !== null && Carbon::parse($location['captured_at'])->gte(now()->subMinutes(2))
            ? $location
            : null;
    }

    /**
     * La direccion guardada de la que salio. Puede ser null si el cliente la
     * borro despues; los datos de la entrega estan copiados en el pedido.
     */
    public function address(): BelongsTo
    {
        return $this->belongsTo(Address::class);
    }

    public function items(): HasMany
    {
        return $this->hasMany(OrderItem::class);
    }

    public function messages(): HasMany
    {
        return $this->hasMany(OrderMessage::class);
    }

    public function reports(): HasMany
    {
        return $this->hasMany(OrderReport::class);
    }

    /** La conversación con el motorista de ahora; la de uno anterior solo la ve el administrador. */
    public function chat(): HasMany
    {
        return $this->messages()->where('courier_id', $this->courier_id);
    }

    public function chatIsOpen(): bool
    {
        return $this->courier_id !== null && $this->isActive();
    }

    public function scopeWithUnreadMessages(Builder $query, User $user): void
    {
        $query->withCount(['messages as unread_messages' => fn (Builder $messages) => $messages
            ->whereColumn('order_messages.courier_id', 'orders.courier_id')
            ->where('sender_id', '!=', $user->id)
            ->whereNull('read_at')]);
    }

    /**
     * ¿Sigue en curso?
     */
    public function isActive(): bool
    {
        return $this->status->isActive();
    }

    /** Da el siguiente aviso de la espera, si ya toca. El llamador mantiene lockForUpdate en una transacción. */
    public function advanceCourierWait(): bool
    {
        $seconds = self::COURIER_WAIT_SECONDS[$this->courier_wait_step ?? 0] ?? null;
        if ($seconds === null || $this->courier_wait_since === null
            || $this->courier_wait_since->gt(now()->subSeconds($seconds))) {
            return false;
        }

        $this->courier_wait_step++;
        $this->save();
        DB::afterCommit(fn () => OrderUpdated::courierWait($this));

        return true;
    }

    /** Listo, sin motorista y con toda la espera cumplida. */
    public function courierIsLate(): bool
    {
        return $this->courier_wait_step >= count(self::COURIER_WAIT_SECONDS);
    }

    /** El llamador debe mantener lockForUpdate dentro de una transacción. */
    public function expirePending(): bool
    {
        if ($this->status !== OrderStatus::Pending
            || $this->acceptance_expires_at === null
            || $this->acceptance_expires_at->isFuture()) {
            return false;
        }

        $this->moveTo(OrderStatus::Cancelled);
        $this->cancellation_reason = 'El restaurante no respondió a tiempo.';
        $this->save();

        DB::afterCommit(fn () => OrderUpdated::announce($this, OrderStatus::Pending->value));

        return true;
    }

    /**
     * Mueve el pedido a otro estado, si la transicion es legal.
     *
     * Devuelve false cuando no lo es, en vez de lanzar una excepcion: quien
     * llama decide que contestar (un 409 con un mensaje claro, por ejemplo).
     *
     * Marca la hora que corresponde al estado nuevo y NO guarda: el guardado
     * lo hace el controlador, para poder meter todo en una transaccion.
     */
    public function moveTo(OrderStatus $status): bool
    {
        if (! $this->status->canMoveTo($status)) {
            return false;
        }

        $this->status = $status;

        $column = $status->timestampColumn();

        if ($column !== null) {
            $this->{$column} = now();
        }

        return true;
    }
}
