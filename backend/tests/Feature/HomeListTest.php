<?php

namespace Tests\Feature;

use App\Enums\OrderStatus;
use App\Models\Order;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class HomeListTest extends TestCase
{
    use DatabaseMigrations;

    public function test_closed_restaurants_are_listed_only_when_there_is_a_menu_to_see(): void
    {
        DB::table('delivery_zones')->insert([
            'name' => 'Zona', 'polygon' => json_encode(['type' => 'Polygon',
                'coordinates' => [[[-90, 14], [-89, 14], [-89, 15], [-90, 15], [-90, 14]]]]),
            'courier_fee' => '1.50', 'platform_fee' => '0.50', 'is_active' => true,
        ]);
        $this->restaurant('Abierto sin platos', open: true);
        $this->dish($this->restaurant('Cerrado con menú', open: false), available: true);
        $this->dish($this->restaurant('Cerrado agotado', open: false), available: false);
        $this->restaurant('Cerrado vacío', open: false);
        $this->dish($this->restaurant('Apagado', open: false, active: false), available: true);

        $rows = $this->getJson('/api/restaurants?latitude=14.2&longitude=-89.2')->assertOk()->json('restaurants');

        $this->assertEqualsCanonicalizing(
            ['Abierto sin platos' => true, 'Cerrado con menú' => false],
            array_column($rows, 'is_open', 'name'),
        );
        $this->assertCount(2, $rows);
    }

    public function test_customer_can_ask_only_for_the_last_orders(): void
    {
        $client = User::factory()->create();
        $restaurant = $this->restaurant('Local', open: true);
        foreach ([1, 2, 3] as $number) {
            (new Order)->forceFill([
                'user_id' => $client->id, 'restaurant_id' => $restaurant, 'status' => OrderStatus::Delivered,
                'subtotal' => '4.00', 'delivery_fee' => '2.00', 'courier_fee' => '1.50', 'platform_fee' => '0.50',
                'total' => '6.00', 'delivery_address' => 'Casa', 'delivery_latitude' => 14.2, 'delivery_longitude' => -89.2,
                'payment_method' => 'cash', 'idempotency_key' => 'ultimos-'.$number, 'created_at' => now()->addMinutes($number),
            ])->save();
        }
        Sanctum::actingAs($client);
        $all = array_column($this->getJson('/api/orders?status=delivered')->assertOk()->json('orders'), 'id');
        $last = array_column($this->getJson('/api/orders?status=delivered&limit=2')->assertOk()->json('orders'), 'id');

        $this->assertCount(3, $all);
        $this->assertSame(array_slice($all, 0, 2), $last);
    }

    private function restaurant(string $name, bool $open, bool $active = true): int
    {
        return DB::table('restaurants')->insertGetId([
            'user_id' => User::factory()->restaurant()->create()->id, 'name' => $name, 'address' => 'Centro',
            'phone' => '70000000', 'latitude' => 14.1, 'longitude' => -89.1, 'is_open' => $open, 'is_active' => $active,
        ]);
    }

    private function dish(int $restaurant, bool $available): void
    {
        $category = DB::table('menu_categories')->insertGetId(['restaurant_id' => $restaurant, 'name' => 'Platos']);
        DB::table('products')->insert([
            'restaurant_id' => $restaurant, 'menu_category_id' => $category, 'name' => 'Pupusa', 'price' => '1.00',
            'is_available' => $available,
        ]);
    }
}
