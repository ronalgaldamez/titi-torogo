<?php

namespace App\Models;

// use Illuminate\Contracts\Auth\MustVerifyEmail;
use App\Enums\OrderStatus;
use App\Enums\UserRole;
use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Illuminate\Support\Str;
use Laravel\Sanctum\HasApiTokens;

class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    /**
     * The attributes that are mass assignable.
     *
     * OJO: 'role' NO esta en esta lista a proposito. Si estuviera, un cliente
     * podria mandar {"role": "admin"} al registrarse y volverse administrador.
     * El perfil se asigna SIEMPRE de forma explicita:  $user->role = UserRole::Client;
     *
     * @var list<string>
     */
    protected $fillable = [
        'name',
        'email',
        'password',
    ];

    /**
     * The attributes that should be hidden for serialization.
     *
     * @var list<string>
     */
    protected $hidden = [
        'password',
        'remember_token',
        'two_factor_secret',
        'two_factor_recovery_codes',
    ];

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'role' => UserRole::class,
            'two_factor_secret' => 'encrypted',
            'two_factor_recovery_codes' => 'encrypted:array',
        ];
    }

    /**
     * ¿El usuario tiene alguno de estos perfiles?
     *
     * Uso:  $user->hasRole(UserRole::Admin)
     *       $user->hasRole(UserRole::Restaurant, UserRole::Admin)
     */
    public function hasRole(UserRole ...$roles): bool
    {
        return in_array($this->role, $roles, true);
    }

    /** Cambia la contraseña y cierra lo que estaba abierto con la anterior. */
    public function replacePassword(string $password): void
    {
        $this->password = $password; // el cast 'hashed' lo encripta
        $this->setRememberToken(Str::random(60));
        $this->save();
        $this->tokens()->delete();
    }

    public function clearTwoFactor(): void
    {
        $this->forceFill([
            'two_factor_secret' => null,
            'two_factor_recovery_codes' => null,
            'two_factor_step' => null,
        ])->save();
    }

    /**
     * El restaurante de esta cuenta.
     *
     * Solo tiene sentido cuando role = Restaurant; en los otros tres perfiles
     * devuelve null. El login vive aqui y la info comercial en Restaurant.
     */
    public function restaurant(): HasOne
    {
        return $this->hasOne(Restaurant::class);
    }

    /**
     * Las direcciones guardadas del cliente.
     */
    public function addresses(): HasMany
    {
        return $this->hasMany(Address::class);
    }

    /**
     * Los pedidos que hizo COMO CLIENTE.
     */
    public function orders(): HasMany
    {
        return $this->hasMany(Order::class);
    }

    public function hasActiveDelivery(?int $exceptOrder = null): bool
    {
        return $this->courierOrders()
            ->whereNotIn('status', OrderStatus::finalValues())
            ->when($exceptOrder !== null, fn ($query) => $query->where('id', '!=', $exceptOrder))
            ->exists();
    }

    /**
     * Los pedidos que lleva COMO MOTORIZADO.
     *
     * Lleva el nombre de la llave explicito porque la convencion de Laravel
     * buscaria 'user_id' — que es la del cliente, no la del motorizado.
     */
    public function courierOrders(): HasMany
    {
        return $this->hasMany(Order::class, 'courier_id');
    }
}
