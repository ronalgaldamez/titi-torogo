<?php

namespace Tests\Feature;

use App\Enums\OrderStatus;
use App\Events\CouriersUpdated;
use App\Events\OrderUpdated;
use App\Jobs\SendPush;
use App\Models\Order;
use App\Models\User;
use App\Support\CourierAvailability;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Queue;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class OrderWithoutCourierTest extends TestCase
{
    use DatabaseMigrations;

    private User $client;

    private User $courier;

    private Order $order;

    protected function setUp(): void
    {
        parent::setUp();
        $this->freezeTime();
        Cache::flush();
        Queue::fake();
        Event::fake([OrderUpdated::class, CouriersUpdated::class]);
        config(['services.fcm.credentials' => base_path('tests/fixtures/firebase.json')]);

        $this->client = $this->withPhone(User::factory()->create(), 'tel-cliente');
        $owner = $this->withPhone(User::factory()->restaurant()->create(), 'tel-local');
        $this->courier = $this->withPhone(User::factory()->courier()->create(), 'tel-moto');
        $this->courier->is_available = true;
        $this->courier->save();
        $restaurant = DB::table('restaurants')->insertGetId([
            'user_id' => $owner->id, 'name' => 'Baruk', 'address' => 'Centro', 'phone' => '70000000',
            'latitude' => 14.1, 'longitude' => -89.1, 'is_open' => true, 'is_active' => true,
        ]);

        $this->order = new Order;
        $this->order->forceFill([
            'user_id' => $this->client->id, 'restaurant_id' => $restaurant, 'status' => OrderStatus::Preparing,
            'subtotal' => '4.00', 'delivery_fee' => '2.00', 'courier_fee' => '1.50', 'platform_fee' => '0.50',
            'total' => '6.00', 'delivery_address' => 'Casa', 'delivery_latitude' => 14.2, 'delivery_longitude' => -89.2,
            'payment_method' => 'cash', 'idempotency_key' => 'sin-motorista-1', 'accepted_at' => now(),
        ])->save();
        $this->order->moveTo(OrderStatus::Ready);
        $this->order->save();
    }

    private function withPhone(User $user, string $phone): User
    {
        $user->createToken('app-movil')->accessToken->forceFill(['fid' => $phone])->save();

        return $user;
    }

    /** Avanza el reloj, pasa el programador y devuelve lo que se mandó. */
    private function after(int $seconds): array
    {
        Queue::fake();
        $this->travel($seconds)->seconds();
        Cache::put(CourierAvailability::key($this->courier->id), [
            'latitude' => 14.1, 'longitude' => -89.1,
            'captured_at' => now()->toISOString(), 'received_at' => now()->toISOString(),
        ], 300);
        $this->artisan('orders:courier-wait')->assertSuccessful();

        return Queue::pushed(SendPush::class)->map(fn (SendPush $job) => [$job->fid, $job->title])->values()->all();
    }

    private function cancel(): \Illuminate\Testing\TestResponse
    {
        Sanctum::actingAs($this->client);

        return $this->postJson("/api/orders/{$this->order->id}/cancel");
    }

    public function test_each_step_is_told_once_and_to_the_right_person(): void
    {
        $this->assertSame([], $this->after(149));
        $this->assertSame([['tel-moto', "Sigue disponible el pedido #{$this->order->id}"]], $this->after(1));
        $this->assertSame([], $this->after(149));
        $this->assertSame([['tel-cliente', 'Seguimos buscando motorista']], $this->after(1));

        Event::fake([OrderUpdated::class]);
        $this->assertSame([], $this->after(300)); // La pantalla abierta muestra el botón de cancelar.
        Event::assertDispatched(OrderUpdated::class, 1);
        $this->after(600);
        Event::assertDispatched(OrderUpdated::class, 1);
        $this->assertSame('ready', $this->order->fresh()->status->value); // Nunca se cancela solo.
    }

    public function test_the_client_can_cancel_only_after_ten_minutes_without_a_courier(): void
    {
        $this->after(150);
        $this->after(150);
        $this->cancel()->assertStatus(409);
        $this->after(299);
        $this->cancel()->assertStatus(409);

        $this->after(1);
        Queue::fake();
        $this->cancel()->assertOk()->assertJsonPath('order.status', 'cancelled')
            ->assertJsonPath('order.cancellation_reason', 'No encontramos motorista a tiempo.');
        $this->cancel()->assertOk();
        // Al local sí se le avisa; al cliente no, porque lo hizo él.
        $this->assertSame(['tel-local'], Queue::pushed(SendPush::class)->pluck('fid')->all());
        $this->assertSame('Ya no hay que entregarlo.', Queue::pushed(SendPush::class)->sole()->body);
    }

    public function test_a_courier_stops_the_wait_and_losing_him_starts_it_again(): void
    {
        $this->after(150);
        $this->after(150);
        $this->after(300);
        Sanctum::actingAs($this->courier);
        $this->postJson("/api/courier/orders/{$this->order->id}/take")->assertOk();
        $this->assertNull($this->order->fresh()->courier_wait_since);
        $this->cancel()->assertStatus(409)
            ->assertJsonPath('message', 'Ya hay un motorista para tu pedido, por eso no se puede cancelar.');
        $this->assertSame([], $this->after(600));

        $this->actingAs(User::factory()->admin()->create(), 'web')
            ->post("/admin/pedidos/{$this->order->id}/liberar")->assertSessionHas('status');
        $this->cancel()->assertStatus(409);
        $this->assertSame([], $this->after(149));
        $this->assertCount(1, $this->after(1));
    }

    public function test_the_admin_sees_the_alert_after_five_minutes(): void
    {
        $admin = User::factory()->admin()->create();
        $this->after(150);
        $this->actingAs($admin, 'web')->get('/admin')->assertOk()->assertDontSee('sin motorista');
        $this->after(150);
        $this->actingAs($admin, 'web')->get('/admin')->assertOk()
            ->assertSee("El pedido #{$this->order->id} está listo y sin motorista");
    }

    public function test_the_dashboard_stops_reloading_after_eight_hours_so_the_session_can_expire(): void
    {
        $this->actingAs(User::factory()->admin()->create(), 'web');
        $url = '/admin?auto='.now()->timestamp;
        $this->get('/admin')->assertSee('http-equiv="refresh"', false)->assertSee($url, false);
        $this->travel(8)->hours();
        $this->get($url)->assertOk()->assertDontSee('http-equiv="refresh"', false);
        $this->get('/admin')->assertSee('http-equiv="refresh"', false);
    }
}
