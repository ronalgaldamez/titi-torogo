<?php

namespace Tests\Feature;

use App\Events\CouriersUpdated;
use App\Events\OrderUpdated;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Exceptions;
use Laravel\Sanctum\Sanctum;
use RuntimeException;
use Tests\TestCase;

class OrderTipTest extends TestCase
{
    use DatabaseMigrations;

    private array $payload;

    public function test_offer_price_is_authoritative_expired_quotes_are_rejected_and_retries_keep_total(): void
    {
        $this->freezeTime();
        $product = \App\Models\Product::findOrFail($this->payload['items'][0]['product_id']);
        $product->offer_enabled = true;
        $product->sale_price = '3.00';
        $product->offer_starts_at = now();
        $product->offer_ends_at = now()->addMinute();
        $product->save();
        $payload = $this->payload;
        $payload['items'][0]['expected_unit_price'] = '0.01';
        $this->postJson('/api/orders', $payload)->assertUnprocessable();
        $this->assertDatabaseCount('orders', 0);
        $payload['items'][0]['expected_unit_price'] = '3.00';
        $this->postJson('/api/orders', $payload)->assertCreated()
            ->assertJsonPath('order.subtotal', '3.00')->assertJsonPath('order.total', '5.00');
        $this->travel(1)->minutes();
        $this->postJson('/api/orders', $payload)->assertOk()->assertJsonPath('order.total', '5.00');
        \App\Models\Order::query()->update(['status' => 'delivered']); // El único motorista queda libre.
        $payload['idempotency_key'] = 'offer-after-expiration';
        $this->postJson('/api/orders', $payload)->assertUnprocessable()->assertJsonValidationErrors('items');
        $this->assertDatabaseCount('orders', 1);
        $payload['items'][0]['expected_unit_price'] = '4.00';
        $this->postJson('/api/orders', $payload)->assertCreated()->assertJsonPath('order.total', '6.00');
    }

    public function test_ordering_needs_a_phone_and_an_active_order_keeps_it(): void
    {
        $user = auth()->user();
        $user->forceFill(['phone' => null])->save();
        $this->postJson('/api/orders', $this->payload)->assertUnprocessable()->assertJsonValidationErrors('phone');
        $this->assertDatabaseCount('orders', 0);

        $this->patchJson('/api/me', ['name' => 'Ana', 'phone' => '7000 1234'])->assertOk();
        $this->postJson('/api/orders', $this->payload)->assertCreated();
        $this->patchJson('/api/me', ['name' => 'Ana', 'phone' => null])
            ->assertUnprocessable()->assertJsonValidationErrors('phone');

        // Un reintento recupera su pedido aunque la cuenta ya no tenga teléfono.
        $user->forceFill(['phone' => null])->save();
        $this->postJson('/api/orders', $this->payload)->assertOk();
    }

    public function test_new_order_has_five_minutes_and_retry_does_not_extend_deadline(): void
    {
        $this->freezeTime();
        $response = $this->postJson('/api/orders', $this->payload)->assertCreated();
        $deadline = $response->json('order.acceptance_expires_at');
        $this->assertSame(now()->addMinutes(5)->toIso8601String(), $deadline);
        $this->travel(2)->minutes();
        $this->postJson('/api/orders', $this->payload)->assertOk()
            ->assertJsonPath('order.acceptance_expires_at', $deadline);
        $this->assertDatabaseCount('orders', 1);
    }

    public function test_order_is_confirmed_and_visible_to_the_kitchen_when_broadcast_fails(): void
    {
        Event::fake([CouriersUpdated::class]);
        Exceptions::fake();
        Event::listen(OrderUpdated::class, fn () => throw new RuntimeException('Reverb no disponible'));

        $id = $this->postJson('/api/orders', $this->payload)->assertCreated()->json('order.id');
        $this->postJson('/api/orders', $this->payload)->assertOk()->assertJsonPath('order.id', $id);
        $this->assertDatabaseCount('orders', 1);
        Exceptions::assertReported(RuntimeException::class);

        $restaurantOwner = \App\Models\Restaurant::findOrFail($this->payload['restaurant_id'])->user;
        Sanctum::actingAs($restaurantOwner);
        $this->getJson('/api/restaurant/orders')->assertOk()->assertJsonPath('orders.0.id', $id);
    }

    public function test_address_edit_with_the_same_fee_requires_confirmation_and_retries_keep_the_snapshot(): void
    {
        $payload = $this->payload;
        $payload['expected_address_version'] = $this->getJson('/api/addresses')->assertOk()
            ->json('addresses.0.delivery_version');
        $addressPath = '/api/addresses/'.$payload['address_id'];
        $address = ['label' => 'Casa', 'address' => 'Nueva dirección', 'latitude' => 14.312345678, 'longitude' => -89.25];
        $updatedVersion = $this->putJson($addressPath, $address)->assertOk()->json('address.delivery_version');
        $this->assertNotSame($payload['expected_address_version'], $updatedVersion);

        $this->postJson('/api/orders', $payload)->assertUnprocessable()
            ->assertJsonValidationErrors('expected_address_version');
        $this->assertDatabaseCount('orders', 0);

        $payload['expected_address_version'] = $updatedVersion;
        $order = $this->postJson('/api/orders', $payload)->assertCreated()
            ->assertJsonPath('order.delivery.address', 'Nueva dirección')
            ->assertJsonPath('order.total', '6.00')->json('order.id');

        $address['address'] = 'Otra dirección';
        $this->putJson($addressPath, $address)->assertOk();
        $this->postJson('/api/orders', $payload)->assertOk()
            ->assertJsonPath('order.id', $order)
            ->assertJsonPath('order.delivery.address', 'Nueva dirección');
        $this->assertDatabaseCount('orders', 1);
    }

    public function test_the_cart_cannot_overwrite_an_address_that_changed_elsewhere(): void
    {
        $path = '/api/addresses/'.$this->payload['address_id'];
        $address = ['label' => 'Casa', 'address' => 'Centro', 'latitude' => 14.3, 'longitude' => -89.25];
        $seen = $this->putJson($path, $address)->assertOk()->json('address.delivery_version');

        $saved = $this->putJson($path, [...$address, 'reference' => 'Portón verde', 'expected_address_version' => $seen])
            ->assertOk()->json('address');
        $this->assertSame('Portón verde', $saved['reference']);

        // La respuesta se perdió y lo manda otra vez: ya está guardado.
        $this->putJson($path, [...$address, 'reference' => 'Portón verde', 'expected_address_version' => $seen])
            ->assertOk()->assertJsonPath('address', $saved);

        $this->putJson($path, [...$address, 'reference' => 'Tarde', 'expected_address_version' => $seen])
            ->assertUnprocessable()->assertJsonValidationErrors('expected_address_version');
        $this->assertSame($saved, $this->getJson('/api/addresses')->json('addresses.0'));
    }

    public function test_delivery_quote_must_match_and_retries_keep_the_original_charge(): void
    {
        $payload = $this->payload;
        $payload['expected_delivery_fee'] = '0.01';
        $this->postJson('/api/orders', $payload)->assertUnprocessable()
            ->assertJsonValidationErrors('expected_delivery_fee');
        $this->assertDatabaseCount('orders', 0);
        unset($payload['expected_delivery_fee']);
        $this->postJson('/api/orders', $payload)->assertUnprocessable();
        $payload = $this->payload;
        DB::table('restaurants')->where('id', $payload['restaurant_id'])->update(['delivery_fee' => '3.00']);
        $this->postJson('/api/orders', $payload)->assertUnprocessable();
        $this->assertDatabaseCount('orders', 0);
        $payload['expected_delivery_fee'] = '3.00';
        $response = $this->postJson('/api/orders', $payload)->assertCreated()
            ->assertJsonPath('order.delivery_fee', '3.00')->assertJsonPath('order.total', '7.00');
        DB::table('restaurants')->where('id', $payload['restaurant_id'])->update(['delivery_fee' => '4.00']);
        $this->postJson('/api/orders', $payload)->assertOk()
            ->assertJsonPath('order.id', $response->json('order.id'))->assertJsonPath('order.total', '7.00');
        $this->assertDatabaseCount('orders', 1);
    }

    protected function setUp(): void
    {
        parent::setUp();
        Event::fake([OrderUpdated::class, CouriersUpdated::class]);
        $client = User::factory()->create();
        $owner = User::factory()->restaurant()->create();
        $restaurant = DB::table('restaurants')->insertGetId([
            'user_id' => $owner->id, 'name' => 'Restaurante', 'address' => 'Centro',
            'phone' => '70000000', 'latitude' => 14.1, 'longitude' => -89.1,
            'is_open' => true, 'is_active' => true,
        ]);
        DB::table('delivery_zones')->insert([
            'name' => 'Zona', 'polygon' => json_encode(['type' => 'Polygon',
                'coordinates' => [[[-90, 14], [-89, 14], [-89, 15], [-90, 15], [-90, 14]]]]),
            'courier_fee' => '1.50', 'platform_fee' => '0.50', 'is_active' => true,
        ]);
        $address = DB::table('addresses')->insertGetId([
            'user_id' => $client->id, 'label' => 'Casa', 'address' => 'Casa',
            'latitude' => 14.2, 'longitude' => -89.2,
        ]);
        $product = DB::table('products')->insertGetId([
            'restaurant_id' => $restaurant, 'name' => 'Sub', 'price' => '4.00',
            'is_available' => true,
        ]);
        $courier = User::factory()->courier()->create();
        $courier->is_available = true;
        $courier->save();
        \Illuminate\Support\Facades\Cache::put(\App\Support\CourierAvailability::key($courier->id), [
            'latitude' => 14.1, 'longitude' => -89.1,
            'captured_at' => now()->toISOString(), 'received_at' => now()->toISOString(),
        ], now()->addMinutes(2));
        Sanctum::actingAs($client);
        $this->payload = [
            'expected_delivery_fee' => '2.00',
            'restaurant_id' => $restaurant, 'address_id' => $address,
            'items' => [['product_id' => $product, 'quantity' => 1]],
            'idempotency_key' => 'tip-test-order',
        ];
    }

    public function test_tip_is_separate_and_retries_and_recovery_keep_original_total(): void
    {
        $payload = $this->payload + ['tip_amount' => '1.25', 'total' => '0.01'];
        $response = $this->postJson('/api/orders', $payload)->assertCreated()
            ->assertJsonPath('order.total', '7.25')->assertJsonPath('order.tip_amount', '1.25')
            ->assertJsonPath('order.courier_fee', '1.50')->assertJsonPath('order.delivery_fee', '2.00');
        $id = $response->json('order.id');
        $pin = $response->json('order.delivery_pin');
        $this->assertMatchesRegularExpression('/^[0-9]{6}$/', $pin);
        $payload['tip_amount'] = '2.00';
        $this->postJson('/api/orders', $payload)->assertOk()
            ->assertJsonPath('order.id', $id)->assertJsonPath('order.total', '7.25')
            ->assertJsonPath('order.tip_amount', '1.25')->assertJsonPath('order.delivery_pin', $pin);
        $this->postJson('/api/orders/recover', ['idempotency_key' => $payload['idempotency_key']])
            ->assertOk()->assertJsonPath('order.tip_amount', '1.25')->assertJsonPath('order.total', '7.25')
            ->assertJsonPath('order.delivery_pin', $pin);
        $this->assertDatabaseCount('orders', 1);
    }

    public function test_no_tip_keeps_previous_total_and_invalid_amounts_are_rejected(): void
    {
        foreach (['-1.00', '1.234', '100.01', 'abc', '1e2', '1,25', null, 1.25] as $tip) {
            $this->postJson('/api/orders', $this->payload + ['tip_amount' => $tip])
                ->assertUnprocessable()->assertJsonValidationErrors('tip_amount');
        }
        $this->assertDatabaseCount('orders', 0);
        $this->postJson('/api/orders', $this->payload)->assertCreated()
            ->assertJsonPath('order.tip_amount', '0.00')->assertJsonPath('order.total', '6.00');
        $payload = $this->payload;
        $payload['idempotency_key'] = 'tip-max-order';
        \App\Models\Order::query()->update(['status' => 'delivered']); // El único motorista queda libre.
        $this->postJson('/api/orders', $payload + ['tip_amount' => '100.00'])->assertCreated()
            ->assertJsonPath('order.total', '106.00');
    }

    public function test_cash_with_must_cover_the_total_and_reaches_courier_and_panel(): void
    {
        // El total es 6.00: 4.00 del plato y 2.00 del envío.
        foreach (['5.99', '56.01', '1000', '-20', 'abc', '20.123', 20] as $cash) {
            $this->postJson('/api/orders', $this->payload + ['cash_with' => $cash])
                ->assertUnprocessable()->assertJsonValidationErrors('cash_with');
        }
        $this->assertDatabaseCount('orders', 0);

        $id = $this->postJson('/api/orders', $this->payload + ['cash_with' => '20.00'])->assertCreated()
            ->assertJsonPath('order.cash_with', '20.00')->assertJsonPath('order.total', '6.00')->json('order.id');
        // El reintento conserva lo que se confirmó.
        $this->postJson('/api/orders', $this->payload + ['cash_with' => '50.00'])->assertOk()
            ->assertJsonPath('order.cash_with', '20.00');

        \App\Models\Order::query()->update(['status' => 'ready']);
        Sanctum::actingAs(User::query()->where('role', 'courier')->firstOrFail());
        $this->getJson('/api/courier/orders/available?latitude=14.1&longitude=-89.1')->assertOk()
            ->assertJsonPath('orders.0.cash_with', '20.00');

        // La cocina no lo recibe; el mismo dueño, cuando es el cliente, sí.
        $owner = \App\Models\Restaurant::findOrFail($this->payload['restaurant_id'])->user;
        Sanctum::actingAs($owner);
        $this->assertArrayNotHasKey('cash_with',
            $this->getJson('/api/restaurant/orders')->assertOk()->assertJsonPath('orders.0.id', $id)->json('orders.0'));
        \App\Models\Order::query()->update(['user_id' => $owner->id]);
        $this->getJson("/api/orders/{$id}")->assertOk()->assertJsonPath('order.cash_with', '20.00');

        $this->actingAs(User::factory()->admin()->create(), 'web')->get(route('admin.orders.show', $id))
            ->assertOk()->assertSee('Paga con $20.00')->assertSee('Vuelto $14.00');
    }

    public function test_the_largest_change_is_allowed(): void
    {
        $this->postJson('/api/orders', $this->payload + ['cash_with' => '56'])->assertCreated()
            ->assertJsonPath('order.cash_with', '56.00');
    }

    public function test_without_cash_with_the_order_is_exact(): void
    {
        $this->postJson('/api/orders', $this->payload)->assertCreated()->assertJsonPath('order.cash_with', null);
    }
}
