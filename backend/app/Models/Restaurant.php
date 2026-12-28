<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

/**
 * La informacion comercial de un restaurante.
 *
 * El login vive en User (relacion user_id); aqui esta lo que ve el cliente
 * en el Home: nombre, logo, direccion, coordenadas y tiempos.
 */
class Restaurant extends Model
{
    use HasFactory, SoftDeletes;

    /**
     * @var list<string>
     */
    protected $fillable = [
        'name',
        'description',
        'address',
        'phone',
        'latitude',
        'longitude',
        'logo_path',
        'prep_time_minutes',
        'delivery_fee',
    ];

    /*
     * OJO: estos NO son fillable a proposito, por el mismo criterio que
     * 'role' en User — nadie los cambia mandando un JSON:
     *
     *   user_id   -> se asigna al crear el restaurante desde el panel
     *   is_active -> lo controla SOLO el administrador
     *   is_local  -> idem (sale en «Sabor de mi pueblo»)
     *   is_open   -> lo cambia el restaurante desde su dashboard
     *   is_busy   -> idem (modo "muy ocupado")
     */

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            // float a proposito: el Home manda coordenadas a Flutter para
            // dibujar el mapa, y un string obligaria a parsearlo alla.
            'latitude' => 'float',
            'longitude' => 'float',

            // delivery_fee SI queda como decimal (string en JSON): el dinero
            // nunca se maneja con float, o aparecen centavos fantasma.
            'delivery_fee' => 'decimal:2',

            'prep_time_minutes' => 'integer',
            'prep_time_min_minutes' => 'integer',
            'is_active' => 'boolean',
            'is_local' => 'boolean',
            'is_open' => 'boolean',
            'is_busy' => 'boolean',
        ];
    }

    /**
     * La cuenta con la que este restaurante entra a la app.
     */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    /**
     * Estimación histórica: solo preparación, sin recorrido de entrega.
     *
     * El AGENDS dice que el modo "muy ocupado" alarga los tiempos:
     * cuando esta activo se suma un 50% mas.
     */
    public function estimatedDeliveryMinutes(): int
    {
        $base = $this->preparationMaximumMinutes();

        return $this->is_busy ? min(45, (int) round($base * 1.5)) : $base;
    }

    // El campo histórico se conserva como máximo para no romper el panel ni clientes anteriores.
    public function preparationMinimumMinutes(): int
    {
        return max(10, min($this->preparationMaximumMinutes(), $this->prep_time_min_minutes ?? $this->prep_time_minutes));
    }

    public function preparationMaximumMinutes(): int
    {
        return max(10, min(45, $this->prep_time_minutes));
    }

    public function estimatedPreparationMinimumMinutes(): int
    {
        $base = $this->preparationMinimumMinutes();

        return $this->is_busy ? min(45, (int) round($base * 1.5)) : $base;
    }

    /**
     * Las categorias de su menu, ya ordenadas como las acomodo el restaurante.
     */
    public function menuCategories(): HasMany
    {
        return $this->hasMany(MenuCategory::class)->orderBy('sort_order');
    }

    public function categories(): BelongsToMany
    {
        return $this->belongsToMany(RestaurantCategory::class, 'restaurant_category_assignments')
            ->where('restaurant_categories.is_active', true)
            ->orderBy('restaurant_categories.sort_order')->orderBy('restaurant_categories.id');
    }

    /**
     * Todos sus productos.
     */
    public function products(): HasMany
    {
        return $this->hasMany(Product::class);
    }

    /**
     * Los pedidos que le hicieron.
     */
    public function orders(): HasMany
    {
        return $this->hasMany(Order::class);
    }
}
