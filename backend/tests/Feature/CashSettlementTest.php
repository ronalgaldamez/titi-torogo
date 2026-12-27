<?php

namespace Tests\Feature;

use App\Models\CashSettlement;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class CashSettlementTest extends TestCase
{
    use DatabaseMigrations;

    private User $admin;

    private User $courier;

    private Restaurant $restaurant;

    protected function setUp(): void
    {
        parent::setUp();
        $this->admin = User::factory()->admin()->create();
        $this->courier = User::factory()->courier()->create(['name' => 'Carlos']);
        $id = DB::table('restaurants')->insertGetId([
            'user_id' => User::factory()->restaurant()->create()->id, 'name' => 'Los Tres', 'address' => 'Centro',
            'phone' => '70000000', 'latitude' => 14.1, 'longitude' => -89.1,
        ]);
        $this->restaurant = Restaurant::findOrFail($id);
    }

    /** Comida $8, envío $2 (motorista 1.50, ToroGo 0.50) y propina $1: cobra $11. */
    private function order(array $changes = []): int
    {
        static $n = 0;

        return DB::table('orders')->insertGetId($changes + [
            'user_id' => $this->admin->id, 'restaurant_id' => $this->restaurant->id,
            'courier_id' => $this->courier->id, 'status' => 'delivered',
            'delivery_address' => 'Casa', 'delivery_latitude' => 14.2, 'delivery_longitude' => -89.2,
            'subtotal' => '8.00', 'delivery_fee' => '2.00', 'courier_fee' => '1.50', 'platform_fee' => '0.50',
            'tip_amount' => '1.00', 'total' => '11.00', 'idempotency_key' => 'cash-'.$n++, 'delivered_at' => now(),
        ]);
    }

    private function receive(string $amount)
    {
        return $this->actingAs($this->admin, 'web')
            ->post(route('admin.cash.receive', $this->courier), ['amount' => $amount]);
    }

    private function pay(string $amount)
    {
        return $this->actingAs($this->admin, 'web')
            ->post(route('admin.cash.pay', $this->restaurant), ['amount' => $amount]);
    }

    public function test_the_cash_goes_from_the_courier_to_torogo_and_then_to_the_restaurant(): void
    {
        $this->order();
        $this->order(['status' => 'picked_up', 'delivered_at' => null]);
        $this->order(['status' => 'cancelled', 'delivered_at' => null]);

        Sanctum::actingAs($this->courier);
        $this->getJson('/api/courier/summary')->assertOk()->assertJsonPath('cash_to_deliver', '8.50');

        $this->pay('8.00')->assertSessionHas('error');
        $this->actingAs($this->admin, 'web')->get(route('admin.cash.index'))->assertOk()
            ->assertSee('Carlos')->assertSee('$8.50')->assertDontSee('Los Tres');

        $this->receive('8.50')->assertSessionHas('status');
        $this->assertSame('0.00', CashSettlement::owedBy($this->courier));
        $this->get(route('admin.cash.index'))->assertOk()->assertSee('Los Tres')->assertSee('$8.00');

        $this->pay('8.00')->assertSessionHas('status');
        $this->get(route('admin.cash.index'))->assertOk()
            ->assertSee('Te entregó Carlos')->assertSee('Le pagaste a Los Tres');
        $this->assertSame(['8.50', '8.00'], CashSettlement::query()->orderBy('id')->pluck('amount')->all());
    }

    public function test_a_second_click_or_an_old_amount_records_nothing(): void
    {
        $this->order();
        $this->order();
        $this->receive('8.50')->assertSessionHas('error');
        $this->assertDatabaseCount('cash_settlements', 0);

        $this->receive('17.00')->assertSessionHas('status');
        $this->receive('17.00')->assertSessionHas('error');
        $this->assertDatabaseCount('cash_settlements', 1);
    }

    public function test_free_delivery_comes_out_of_the_restaurants_part(): void
    {
        $this->order(['delivery_fee' => '0.00', 'total' => '9.00']);
        $this->receive('6.50')->assertSessionHas('status');
        $this->pay('6.00')->assertSessionHas('status');
    }

    public function test_only_an_administrator_can_record_cash(): void
    {
        $this->order();
        $this->post(route('admin.cash.receive', $this->courier), ['amount' => '8.50'])->assertRedirect(route('login'));
        $this->actingAs($this->courier)
            ->post(route('admin.cash.receive', $this->courier), ['amount' => '8.50'])->assertForbidden();
        $this->assertDatabaseCount('cash_settlements', 0);
    }
}
