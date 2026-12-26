<?php

namespace Tests\Feature;

use App\Enums\OrderStatus;
use App\Events\CouriersUpdated;
use App\Events\OrderUpdated;
use App\Jobs\SendPush;
use App\Models\Order;
use App\Models\User;
use App\Support\CourierAvailability;
use App\Support\OrderPush;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Http\Client\RequestException;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use Laravel\Sanctum\PersonalAccessToken;
use Tests\TestCase;

class OrderPushTest extends TestCase
{
    use DatabaseMigrations;

    private User $client;

    private User $owner;

    private User $courier;

    private int $restaurant;

    protected function setUp(): void
    {
        parent::setUp();
        Cache::flush();
        Queue::fake();
        Event::fake([OrderUpdated::class, CouriersUpdated::class]);
        config(['services.fcm.credentials' => base_path('tests/fixtures/firebase.json')]);

        $this->client = $this->withPhone(User::factory()->create(), 'tel-cliente');
        $this->owner = $this->withPhone(User::factory()->restaurant()->create(), 'tel-local');
        $this->courier = $this->withPhone(User::factory()->courier()->create(), 'tel-moto');
        $this->courier->is_available = true;
        $this->courier->save();
        $this->restaurant = DB::table('restaurants')->insertGetId([
            'user_id' => $this->owner->id, 'name' => 'Baruk', 'address' => 'Centro', 'phone' => '70000000',
            'latitude' => 14.1, 'longitude' => -89.1, 'is_open' => true, 'is_active' => true,
        ]);
    }

    private function withPhone(User $user, string $phone): User
    {
        $user->createToken('app-movil')->accessToken->forceFill(['fid' => $phone])->save();

        return $user;
    }

    private function order(OrderStatus $status): Order
    {
        $order = new Order;
        $order->forceFill([
            'user_id' => $this->client->id, 'restaurant_id' => $this->restaurant, 'status' => $status,
            'subtotal' => '4.00', 'delivery_fee' => '2.00', 'courier_fee' => '1.50', 'platform_fee' => '0.50',
            'total' => '6.00', 'delivery_address' => 'Casa privada', 'delivery_latitude' => 14.2,
            'delivery_longitude' => -89.2, 'payment_method' => 'cash', 'idempotency_key' => uniqid('push-', true),
        ])->save();
        DB::table('order_items')->insert([
            'order_id' => $order->id, 'name' => 'Pupusa', 'unit_price' => '2.00', 'quantity' => 2, 'subtotal' => '4.00',
        ]);

        return $order->fresh();
    }

    private function courierAt(float $latitude): void
    {
        Cache::put(CourierAvailability::key($this->courier->id), [
            'latitude' => $latitude, 'longitude' => -89.1,
            'captured_at' => now()->toISOString(), 'received_at' => now()->toISOString(),
        ], 300);
    }

    /** @return array<int, array{string, string, string}> */
    private function sent(): array
    {
        return Queue::pushed(SendPush::class)
            ->map(fn (SendPush $job) => [$job->fid, $job->title, $job->body])->values()->all();
    }

    public function test_a_new_order_rings_only_in_the_kitchen_without_the_delivery_fee(): void
    {
        $order = $this->order(OrderStatus::Pending);
        OrderUpdated::announce($order);

        $this->assertSame([['tel-local', "Pedido nuevo #{$order->id}", '2 platos · $4.00']], $this->sent());
    }

    public function test_the_client_hears_the_steps_that_matter(): void
    {
        foreach ([
            [OrderStatus::Accepted, 'pending', 'Aceptaron tu pedido'],
            [OrderStatus::PickedUp, 'ready', 'Tu pedido va en camino'],
            [OrderStatus::Rejected, 'pending', 'No pudieron tomar tu pedido'],
            [OrderStatus::Cancelled, 'accepted', 'Tu pedido se canceló'],
        ] as [$status, $previous, $title]) {
            Queue::fake();
            OrderUpdated::announce($this->order($status), $previous);
            $toClient = array_filter($this->sent(), fn ($sent) => $sent[0] === 'tel-cliente');
            $this->assertSame([$title], array_column($toClient, 1));
        }

        Queue::fake();
        OrderUpdated::announce($this->order(OrderStatus::Preparing), 'accepted');
        OrderUpdated::announce($this->order(OrderStatus::Delivered), 'picked_up');
        $own = $this->order(OrderStatus::Cancelled);
        $own->cancellation_reason = Order::CANCELLED_BY_CUSTOMER;
        OrderUpdated::announce($own, 'pending');
        Queue::assertNothingPushed();
    }

    public function test_an_expired_order_tells_the_client_why(): void
    {
        $order = $this->order(OrderStatus::Pending);
        $order->forceFill(['acceptance_expires_at' => now()->subSecond()])->save();
        $order->expirePending();

        $this->assertSame([['tel-cliente', 'Tu pedido se canceló', 'El restaurante no respondió a tiempo.']], $this->sent());
    }

    public function test_a_ready_order_rings_only_for_free_couriers_nearby(): void
    {
        $order = $this->order(OrderStatus::Ready);

        OrderUpdated::announce($order, 'preparing'); // Sin ubicación reciente.
        $this->courierAt(14.15); // A más de 5 km.
        OrderUpdated::announce($order, 'preparing');
        Queue::assertNothingPushed();

        $this->courierAt(14.11);
        OrderUpdated::announce($order, 'preparing');
        $this->assertSame([['tel-moto', "Pedido disponible #{$order->id}", 'Baruk · $6.00']], $this->sent());

        Queue::fake();
        $busy = $this->order(OrderStatus::PickedUp);
        $busy->forceFill(['courier_id' => $this->courier->id])->save();
        OrderUpdated::announce($order, 'preparing');
        Queue::assertNothingPushed();
    }

    public function test_a_courier_hears_an_assignment_but_not_the_order_he_took(): void
    {
        $this->courierAt(14.1);
        $order = $this->order(OrderStatus::Ready);
        $this->actingAs($this->admin())->post("/admin/pedidos/{$order->id}/motorizado", ['courier_id' => $this->courier->id])
            ->assertSessionHas('status');
        $this->assertSame([['tel-moto', "Te asignaron el pedido #{$order->id}", 'Baruk']], $this->sent());

        Queue::fake();
        DB::table('orders')->update(['courier_id' => null]);
        app('auth')->forgetGuards();
        $token = $this->courier->createToken('otro')->plainTextToken;
        $this->withToken($token)->postJson("/api/courier/orders/{$order->id}/take")->assertOk();
        Queue::assertNothingPushed();
    }

    private function admin(): User
    {
        $admin = User::factory()->create();
        $admin->role = \App\Enums\UserRole::Admin;
        $admin->save();

        return $admin;
    }

    public function test_an_order_cancelled_by_the_admin_stops_the_kitchen_and_the_courier(): void
    {
        $admin = $this->admin();
        $cooking = $this->order(OrderStatus::Preparing);
        $this->actingAs($admin)->post("/admin/pedidos/{$cooking->id}/cancelar")->assertSessionHas('status');
        $this->assertEqualsCanonicalizing(['tel-local', 'tel-cliente'], array_column($this->sent(), 0));

        Queue::fake();
        $moving = $this->order(OrderStatus::PickedUp);
        $moving->forceFill(['courier_id' => $this->courier->id])->save();
        $this->actingAs($admin)->post("/admin/pedidos/{$moving->id}/cancelar")->assertSessionHas('status');
        $this->assertEqualsCanonicalizing(['tel-moto', 'tel-cliente'], array_column($this->sent(), 0));
    }

    public function test_a_courier_hears_when_the_admin_takes_his_order_away(): void
    {
        $this->courierAt(14.1);
        $admin = $this->admin();
        $order = $this->order(OrderStatus::Ready);
        $order->forceFill(['courier_id' => $this->courier->id])->save();
        $lost = ['tel-moto', "Ya no llevás el pedido #{$order->id}", 'Baruk · Lo cambió ToroGo.'];

        $other = $this->withPhone(User::factory()->courier()->create(), 'tel-otro');
        $this->actingAs($admin)->post("/admin/pedidos/{$order->id}/motorizado", ['courier_id' => $other->id])->assertSessionHas('status');
        $this->assertSame([$lost, ['tel-otro', "Te asignaron el pedido #{$order->id}", 'Baruk']], $this->sent());

        // Liberado: no se le ofrece otra vez al mismo.
        Queue::fake();
        $order->fresh()->forceFill(['courier_id' => $this->courier->id])->save();
        $this->actingAs($admin)->post("/admin/pedidos/{$order->id}/liberar")->assertSessionHas('status');
        $this->assertSame([$lost], $this->sent());
    }

    public function test_a_rejected_google_permission_is_not_reused(): void
    {
        Cache::put('fcm-access-token', 'vieja', 3000);
        Http::fake(['fcm.googleapis.com/*' => Http::response([], 401)]);
        $this->assertThrows(
            fn () => (new SendPush('tel', 7, 'canal', 'a', 'b', now()->addMinute()->getTimestamp()))->handle(),
            RequestException::class,
        );
        $this->assertNull(Cache::get('fcm-access-token'));
    }

    public function test_a_chat_message_rings_only_for_the_other_person_and_never_says_what(): void
    {
        $order = $this->order(OrderStatus::PickedUp);
        $order->forceFill(['courier_id' => $this->courier->id])->save();
        $send = fn (User $user, string $key) => $this->actingAs($user, 'sanctum')->postJson(
            "/api/orders/{$order->id}/messages", ['body' => 'Casa verde', 'idempotency_key' => $key],
        )->assertOk();
        $notice = fn (string $phone) => [[$phone, 'Mensaje nuevo', "Te escribieron por el pedido #{$order->id}."]];

        $send($this->client, 'mensaje-uno');
        $send($this->client, 'mensaje-uno'); // Un reintento no vuelve a avisar.
        $this->assertSame($notice('tel-moto'), $this->sent());

        Queue::fake();
        $send($this->courier, 'mensaje-dos');
        $this->assertSame($notice('tel-cliente'), $this->sent());
    }

    public function test_a_phone_belongs_to_one_session_and_stops_with_it(): void
    {
        $this->putJson('/api/device', ['fid' => 'tel-local'])->assertUnauthorized();

        $token = $this->client->createToken('app-movil')->plainTextToken;
        $this->withToken($token)->putJson('/api/device', [])->assertUnprocessable();
        // El teléfono del local entra ahora con la cuenta del cliente.
        $this->withToken($token)->putJson('/api/device', ['fid' => 'tel-local'])->assertOk();
        OrderUpdated::announce($this->order(OrderStatus::Pending));
        Queue::assertNothingPushed();

        $this->withToken($token)->postJson('/api/logout')->assertOk();
        $this->assertDatabaseMissing('personal_access_tokens', ['fid' => 'tel-local']);

        // Una sesión vencida que todavía no se limpió.
        PersonalAccessToken::query()->update(['created_at' => now()->subMinutes(config('sanctum.expiration') + 1)]);
        OrderUpdated::announce($this->order(OrderStatus::Accepted), 'pending');
        Queue::assertNothingPushed();
    }

    public function test_an_expired_session_is_told_once_and_only_to_who_works_with_the_app(): void
    {
        OrderPush::warnExpiredSessions();
        Queue::assertNothingPushed();

        PersonalAccessToken::query()->update(['created_at' => now()->subMinutes(config('sanctum.expiration'))]);
        OrderPush::warnExpiredSessions();
        OrderPush::warnExpiredSessions();

        $this->assertSame([
            ['tel-local', 'Tu sesión venció', 'Entrá de nuevo para seguir recibiendo pedidos.'],
            ['tel-moto', 'Tu sesión venció', 'Entrá de nuevo para seguir recibiendo pedidos.'],
        ], $this->sent());
        $this->assertSame(['torogo_pedidos_v1', 'torogo_motorizado_v1'],
            Queue::pushed(SendPush::class)->pluck('channel')->all());
    }

    public function test_only_what_the_open_app_does_not_ring_by_itself_is_shown_there(): void
    {
        $this->courierAt(14.1);
        OrderUpdated::announce($this->order(OrderStatus::Pending));
        OrderUpdated::announce($this->order(OrderStatus::Ready), 'preparing');
        OrderUpdated::announce($this->order(OrderStatus::Accepted), 'pending');
        $assigned = $this->order(OrderStatus::Ready);
        $assigned->forceFill(['courier_id' => $this->courier->id])->save();
        OrderUpdated::announce($assigned, 'ready');

        $this->assertSame([false, false, true, true], Queue::pushed(SendPush::class)->pluck('whenOpen')->all());
    }

    public function test_without_firebase_nothing_is_queued(): void
    {
        config(['services.fcm.credentials' => null]);
        OrderUpdated::announce($this->order(OrderStatus::Pending));
        Queue::assertNothingPushed();
    }

    public function test_a_push_failure_never_reaches_the_order(): void
    {
        Queue::shouldReceive('connection')->andThrow(new \RuntimeException('Redis caído'));
        $order = $this->order(OrderStatus::Pending);
        OrderUpdated::announce($order);
        $this->assertDatabaseHas('orders', ['id' => $order->id, 'status' => 'pending']);
    }

    public function test_the_message_firebase_receives(): void
    {
        $this->freezeTime();
        Cache::put('fcm-access-token', 'llave-temporal', 60);
        Http::fake(['fcm.googleapis.com/*' => Http::sequence()
            ->push(['name' => 'ok'])
            ->push(['error' => ['details' => [['errorCode' => 'UNREGISTERED']]]], 404)
            ->push(['error' => ['message' => 'caído']], 503)]);
        $push = fn (int $seconds) => (new SendPush(
            'tel-local', 7, 'torogo_pedidos_v1', 'Pedido nuevo #7', '2 platos · $4.00', now()->addSeconds($seconds)->getTimestamp(),
        ))->handle();

        $push(0); // Ya venció: no se manda.
        Http::assertNothingSent();

        $push(300);
        Http::assertSent(fn ($request) => $request->url() === 'https://fcm.googleapis.com/v1/projects/torogo-pruebas/messages:send'
            && $request->hasHeader('Authorization', 'Bearer llave-temporal')
            && $request['message'] === [
                'fid' => 'tel-local',
                'notification' => ['title' => 'Pedido nuevo #7', 'body' => '2 platos · $4.00'],
                'data' => ['order_id' => '7', 'when_open' => ''],
                'android' => ['priority' => 'HIGH', 'ttl' => '300s',
                    'notification' => ['channel_id' => 'torogo_pedidos_v1', 'tag' => 'pedido-7']],
            ]);

        $push(300); // La app se desinstaló: se olvida ese teléfono.
        $this->assertDatabaseMissing('personal_access_tokens', ['fid' => 'tel-local']);

        $this->expectException(RequestException::class); // La cola lo reintenta.
        $push(300);
    }
}
