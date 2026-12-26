<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class OrderReport extends Model
{
    public const REASONS = [
        'harassment' => 'Acoso o falta de respeto',
        'personal_data' => 'Pidió el número u otros datos',
        'threat' => 'Amenaza o peligro',
        'other' => 'Otro problema',
    ];

    protected $fillable = ['order_id', 'reporter_id', 'reported_id', 'reason', 'details'];

    protected function casts(): array
    {
        return ['resolved_at' => 'datetime'];
    }

    public function order(): BelongsTo
    {
        return $this->belongsTo(Order::class)->withTrashed();
    }

    public function reporter(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reporter_id');
    }

    public function reported(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reported_id');
    }
}
