<?php

namespace Tests\Feature;

use App\Enums\OrderStatus;
use App\Models\Order;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class TopProductsTest extends TestCase
{
    use DatabaseMigrations;

    public function test_menu_lists_the_dishes_that_appear_in_most_delivered_orders(): void
    {
        $customers = User::factory()->count(5)->create()->modelKeys();
        $restaurant = DB::table('restaurants')->insertGetId([
            'user_id' => User::factory()->restaurant()->create()->id, 'name' => 'Local', 'address' => 'Centro',
            'phone' => '70000000', 'latitude' => 14.1, 'longitude' => -89.1, 'is_open' => true, 'is_active' => true,
        ]);
        $category = DB::table('menu_categories')->insertGetId(['restaurant_id' => $restaurant, 'name' => 'Platos']);
        $dish = fn (string $name, bool $available = true): int => DB::table('products')->insertGetId([
            'restaurant_id' => $restaurant, 'menu_category_id' => $category, 'name' => $name, 'price' => '1.00',
            'is_available' => $available,
        ]);
        $number = 0;
        $sell = function (int $product, int $orders, int $quantity = 1, OrderStatus $status = OrderStatus::Delivered, int $daysAgo = 1, bool $sameCustomer = false) use ($customers, $restaurant, &$number): void {
            for ($i = 0; $i < $orders; $i++) {
                $order = (new Order)->forceFill([
                    'user_id' => $customers[$sameCustomer ? 0 : $i], 'restaurant_id' => $restaurant, 'status' => $status,
                    'subtotal' => '4.00', 'delivery_fee' => '2.00', 'courier_fee' => '1.50', 'platform_fee' => '0.50',
                    'total' => '6.00', 'delivery_address' => 'Casa', 'delivery_latitude' => 14.2, 'delivery_longitude' => -89.2,
                    'payment_method' => 'cash', 'idempotency_key' => 'top-'.(++$number), 'delivered_at' => now()->subDays($daysAgo),
                ]);
                $order->save();
                $order->items()->create([
                    'product_id' => $product, 'name' => 'Plato', 'unit_price' => '1.00', 'quantity' => $quantity, 'subtotal' => '1.00',
                ]);
            }
        };

        $many = $dish('Muchas unidades, tres pedidos');
        $most = $dish('Cuatro pedidos');
        $sell($many, 3, quantity: 10);
        $sell($most, 4);
        $sell($dish('Solo dos pedidos'), 2, quantity: 20);
        $sell($dish('Un solo cliente'), 5, sameCustomer: true);
        $sell($dish('Cancelado'), 5, status: OrderStatus::Cancelled);
        $sell($dish('De hace meses'), 5, daysAgo: 100);
        $sell($dish('Agotado', available: false), 5);

        $url = '/api/restaurants/'.$restaurant;

        // Nueve platos disponibles: de los cinco que cumplen caben cuatro.
        $more = array_map($dish, ['Tercero', 'Cuarto', 'Quinto']);
        foreach ($more as $id) {
            $sell($id, 3);
        }
        $this->getJson($url)->assertOk()->assertJsonPath('top_product_ids', [$most, $many, $more[0], $more[1]]);

        // Con más carta caben todos los que cumplen, y nadie más.
        foreach (range(1, 6) as $n) {
            $dish('Relleno '.$n);
        }
        $this->getJson($url)->assertOk()->assertJsonPath('top_product_ids', [$most, $many, ...$more]);
    }
}
