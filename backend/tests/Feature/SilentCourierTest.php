<?php

namespace Tests\Feature;

use App\Models\Order;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class SilentCourierTest extends TestCase
{
    use RefreshDatabase;

    private const ALERT = 'no manda su ubicación desde';

    private function readyOrder(): Order
    {
        $restaurant = DB::table('restaurants')->insertGetId([
            'user_id' => User::factory()->restaurant()->create()->id,
            'name' => 'Local', 'address' => 'Centro', 'phone' => '70000000',
            'latitude' => 14.1, 'longitude' => -89.1,
        ]);

        return Order::findOrFail(DB::table('orders')->insertGetId([
            'user_id' => User::factory()->create()->id, 'restaurant_id' => $restaurant, 'status' => 'ready',
            'delivery_address' => 'Casa', 'delivery_latitude' => 14.2, 'delivery_longitude' => -89.2,
            'subtotal' => '3.00', 'delivery_fee' => '2.00', 'courier_fee' => '1.50',
            'platform_fee' => '0.50', 'total' => '5.00', 'idempotency_key' => fake()->uuid(),
        ]));
    }

    private function panel(): \Illuminate\Testing\TestResponse
    {
        return $this->actingAs($this->admin ??= User::factory()->admin()->create(), 'web')
            ->get(route('admin.dashboard'))->assertOk();
    }

    private ?User $admin = null;

    public function test_panel_warns_when_the_courier_stops_sending_and_clears_with_a_new_signal(): void
    {
        $this->freezeSecond();
        $order = $this->readyOrder();
        $courier = User::factory()->courier()->create();
        Sanctum::actingAs($courier);
        $this->postJson("/api/courier/orders/{$order->id}/take")->assertOk();

        // Lo tomó y nunca mandó una ubicación: cuenta desde que lo tomó.
        $this->travel(299)->seconds();
        $this->panel()->assertDontSee(self::ALERT);
        $this->travel(1)->seconds();
        $this->panel()->assertSee("pedido #{$order->id} ".self::ALERT)->assertSee('Todavía no recoge la comida.');

        $updated = $order->refresh()->updated_at;
        Sanctum::actingAs($courier);
        $this->patchJson("/api/courier/orders/{$order->id}/location", [
            'latitude' => 14.15, 'longitude' => -89.15, 'accuracy' => 12, 'captured_at' => now()->toISOString(),
        ])->assertOk()->assertJsonPath('accepted', true);
        $this->panel()->assertDontSee(self::ALERT);
        $this->assertEquals($updated, $order->refresh()->updated_at);

        $this->travel(5)->minutes();
        DB::table('orders')->where('id', $order->id)->update(['status' => 'picked_up']);
        $this->panel()->assertSee('Ya recogió la comida.');
        DB::table('orders')->where('id', $order->id)->update(['status' => 'delivered']);
        $this->panel()->assertDontSee(self::ALERT);
    }

    public function test_changing_or_removing_the_courier_restarts_the_count(): void
    {
        $order = $this->readyOrder();
        $order->courier_id = User::factory()->courier()->create()->id;
        $order->save();
        $this->travel(6)->minutes();
        $this->panel()->assertSee(self::ALERT);

        $this->post(route('admin.orders.assign', $order), ['courier_id' => User::factory()->courier()->create()->id])
            ->assertSessionMissing('error');
        $this->panel()->assertDontSee(self::ALERT);

        $this->travel(6)->minutes();
        $this->panel()->assertSee(self::ALERT);
        $this->post(route('admin.orders.release', $order))->assertSessionMissing('error');
        $this->panel()->assertDontSee(self::ALERT);
        $this->assertNull($order->refresh()->courier_seen_at);
    }
}
