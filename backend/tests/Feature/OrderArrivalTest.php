<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class OrderArrivalTest extends TestCase
{
    use DatabaseMigrations;

    public function test_customer_sees_an_arrival_window_only_while_it_can_be_trusted(): void
    {
        config(['cache.default' => 'array']);
        Cache::flush();
        $this->freezeSecond();
        $restaurant = DB::table('restaurants')->insertGetId([
            'user_id' => User::factory()->restaurant()->create()->id, 'name' => 'Local', 'address' => 'Centro',
            'phone' => '70000000', 'latitude' => 14.1, 'longitude' => -89.1,
            'prep_time_min_minutes' => 20, 'prep_time_minutes' => 30,
        ]);
        $customer = User::factory()->create();
        $courier = User::factory()->courier()->create(['vehicle' => 'moto']);
        // 0.02 grados al norte: 2.22 km en línea recta, 7.5 minutos.
        $id = DB::table('orders')->insertGetId([
            'user_id' => $customer->id, 'restaurant_id' => $restaurant, 'status' => 'pending',
            'delivery_address' => 'Casa', 'delivery_latitude' => 14.12, 'delivery_longitude' => -89.1,
            'subtotal' => '3.00', 'delivery_fee' => '2.00', 'courier_fee' => '1.50',
            'platform_fee' => '0.50', 'total' => '5.00', 'idempotency_key' => fake()->uuid(),
        ]);
        Sanctum::actingAs($customer);
        $minutes = function (string $url, string $path) use ($id): ?array {
            $window = $this->getJson("/api/orders/{$id}{$url}")->assertOk()->json($path);

            return $window === null ? null : array_map(
                fn (string $at): int => (int) round(now()->diffInSeconds($at) / 60),
                $window,
            );
        };
        $move = fn (array $values) => DB::table('orders')->where('id', $id)->update($values);

        $this->assertNull($minutes('', 'order.arrival'));

        // Cocina de 20 a 30, más el viaje y los márgenes.
        $move(['status' => 'preparing', 'accepted_at' => now()]);
        $this->assertSame(['from' => 27, 'to' => 56], $minutes('', 'order.arrival'));

        // Atrasada: falta el viaje completo, no lo que quedaba de la primera cuenta.
        $this->travel(38)->minutes();
        $this->assertSame(['from' => 7, 'to' => 18], $minutes('', 'order.arrival'));
        $this->travel(3)->minutes();
        $this->assertNull($minutes('', 'order.arrival'));

        $move(['status' => 'ready']);
        $this->assertNull($minutes('', 'order.arrival'));

        // Va por la comida: 1.11 km al local y 2.22 km a la casa.
        $at = fn (float $latitude) => Cache::put("courier-location:{$id}:{$courier->id}", [
            'latitude' => $latitude, 'longitude' => -89.1, 'accuracy' => 12.0,
            'captured_at' => now()->toISOString(), 'received_at' => now()->toIso8601String(),
        ], now()->addHour());
        $move(['courier_id' => $courier->id]);
        $at(14.09);
        $this->assertSame(['from' => 11, 'to' => 22], $minutes('', 'order.arrival'));
        Cache::flush();

        $move(['status' => 'picked_up', 'picked_up_at' => now()]);
        $this->assertSame(['from' => 7, 'to' => 16], $minutes('', 'order.arrival'));
        // Ahora va a 1.11 km de la casa.
        $at(14.11);
        $this->assertSame(['from' => 4, 'to' => 11], $minutes('/location', 'arrival'));
        $this->getJson("/api/orders/{$id}")->assertJsonPath('order.courier.vehicle', 'Moto');

        $courier->forceFill(['vehicle' => 'bicicleta'])->save();
        $this->assertSame(['from' => 8, 'to' => 17], $minutes('/location', 'arrival'));

        // Sin ubicación reciente y ya pasada la hora, no se inventa otra.
        $this->travel(30)->minutes();
        $this->assertNull($minutes('/location', 'arrival'));

        $move(['status' => 'delivered']);
        $this->assertNull($minutes('', 'order.arrival'));
    }

    public function test_the_cart_shows_how_long_it_would_take_only_inside_the_zone(): void
    {
        DB::table('delivery_zones')->insert([
            'name' => 'Zona', 'polygon' => json_encode(['type' => 'Polygon',
                'coordinates' => [[[-90, 14], [-89, 14], [-89, 15], [-90, 15], [-90, 14]]]]),
            'courier_fee' => '1.50', 'platform_fee' => '0.50', 'is_active' => true,
        ]);
        $restaurant = DB::table('restaurants')->insertGetId([
            'user_id' => User::factory()->restaurant()->create()->id, 'name' => 'Local', 'address' => 'Centro',
            'phone' => '70000000', 'latitude' => 14.1, 'longitude' => -89.1,
            'prep_time_min_minutes' => 20, 'prep_time_minutes' => 30,
        ]);
        $arrival = fn (string $query): ?array => $this->getJson("/api/restaurants/{$restaurant}{$query}")
            ->assertOk()->json('restaurant.arrival_minutes');

        // 27 a 56 minutos, como en el seguimiento, de 5 en 5 hacia arriba.
        $this->assertSame(['from' => 30, 'to' => 60], $arrival('?latitude=14.12&longitude=-89.1'));
        $this->assertNull($arrival('?latitude=13.5&longitude=-89.1'));
        $this->assertNull($arrival(''));
    }
}
