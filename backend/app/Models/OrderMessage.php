<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** Un mensaje entre el cliente y el motorista de un pedido. */
class OrderMessage extends Model
{
    public const UPDATED_AT = null;

    public const RETENTION_DAYS = 90;

    protected $fillable = ['courier_id', 'sender_id', 'body', 'idempotency_key'];

    protected function casts(): array
    {
        return ['read_at' => 'datetime'];
    }

    public function sender(): BelongsTo
    {
        return $this->belongsTo(User::class, 'sender_id');
    }

    /** Lo que se puede borrar: un chat con un reporte abierto es la prueba del reclamo. */
    public function scopeErasable(Builder $query): void
    {
        $query->whereNotIn('order_id', OrderReport::query()->whereNull('resolved_at')->select('order_id'));
    }
}
