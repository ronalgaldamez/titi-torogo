<?php

namespace Tests\Feature;

use App\Enums\OrderStatus;
use App\Events\OrderChatUpdated;
use App\Models\Order;
use App\Models\OrderMessage;
use App\Models\OrderReport;
use App\Models\User;
use App\Support\AccountEraser;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Event;
use Illuminate\Testing\TestResponse;
use Laravel\Sanctum\Sanctum;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class OrderChatTest extends TestCase
{
    use RefreshDatabase;

    private User $client;

    private User $courier;

    private User $owner;

    private Order $order;

    protected function setUp(): void
    {
        parent::setUp();
        $this->owner = User::factory()->restaurant()->create();
        $this->courier = User::factory()->courier()->create(['name' => 'Carlos Mejía']);
        $this->client = User::factory()->create(['name' => 'Ana López']);
        $restaurant = DB::table('restaurants')->insertGetId([
            'user_id' => $this->owner->id, 'name' => 'Local', 'address' => 'Centro',
            'phone' => '70000000', 'latitude' => 14.1, 'longitude' => -89.1,
        ]);
        $this->order = Order::unguarded(fn () => Order::create([
            'user_id' => $this->client->id, 'restaurant_id' => $restaurant,
            'courier_id' => $this->courier->id, 'status' => OrderStatus::PickedUp,
            'delivery_address' => 'Casa', 'delivery_latitude' => 14.2, 'delivery_longitude' => -89.2,
            'subtotal' => '4.00', 'delivery_fee' => '2.00', 'courier_fee' => '1.50',
            'platform_fee' => '0.50', 'total' => '6.00', 'idempotency_key' => 'chat-test',
        ]));
        Event::fake();
    }

    private function send(User $user, string $body, string $key = 'mensaje-uno'): TestResponse
    {
        Sanctum::actingAs($user);

        return $this->postJson($this->url(), ['body' => $body, 'idempotency_key' => $key]);
    }

    private function url(string $path = 'messages'): string
    {
        return "/api/orders/{$this->order->id}/{$path}";
    }

    private function report(User $user, string $reason = 'harassment', ?User $reported = null): TestResponse
    {
        Sanctum::actingAs($user);

        return $this->postJson($this->url('report'), [
            'reported_id' => ($reported ?? ($user->is($this->client) ? $this->courier : $this->client))->id,
            'reason' => $reason, 'details' => 'Me escribió feo',
        ]);
    }

    public function test_client_and_courier_talk_and_opening_the_chat_marks_it_read(): void
    {
        $this->send($this->courier, 'No encuentro la casa')->assertOk()
            ->assertJsonPath('other_name', 'Ana')->assertJsonPath('messages.0.mine', true)
            ->assertJsonPath('messages.0.read', false);
        Event::assertDispatchedTimes(OrderChatUpdated::class, 1);
        // El texto no viaja por el canal, que el restaurante también puede oír.
        $this->assertSame(['order_id' => $this->order->id], (new OrderChatUpdated($this->order->id))->broadcastWith());

        Sanctum::actingAs($this->client);
        $this->getJson('/api/orders/'.$this->order->id)->assertJsonPath('order.unread_messages', 1);
        $this->getJson($this->url())->assertOk()->assertJsonPath('other_name', 'Carlos Mejía')
            ->assertJsonPath('is_open', true)->assertJsonPath('messages.0.mine', false)
            ->assertJsonPath('messages.0.body', 'No encuentro la casa');
        $this->getJson('/api/orders/'.$this->order->id)->assertJsonPath('order.unread_messages', 0);

        $this->send($this->client, 'Ya salgo')->assertOk()->assertJsonPath('messages.0.read', true);
        Sanctum::actingAs($this->courier);
        $this->getJson('/api/courier/orders')->assertJsonPath('orders.0.unread_messages', 1);
    }

    public function test_a_retry_does_not_repeat_the_message(): void
    {
        $this->send($this->client, 'Ya salgo')->assertOk();
        $this->order->forceFill(['status' => OrderStatus::Delivered])->save();
        $this->send($this->client, 'Ya salgo')->assertOk()->assertJsonCount(1, 'messages');
        $this->assertDatabaseCount('order_messages', 1);
    }

    public function test_nobody_else_can_read_write_or_report(): void
    {
        foreach ([$this->owner, User::factory()->create(), User::factory()->courier()->create()] as $user) {
            $this->send($user, 'Hola')->assertNotFound();
            $this->getJson($this->url())->assertNotFound();
            $this->report($user)->assertNotFound();
        }
        $this->app['auth']->forgetGuards();
        $this->getJson($this->url())->assertUnauthorized();
    }

    public function test_the_chat_opens_with_a_courier_and_closes_as_history(): void
    {
        $this->send($this->client, 'Hola')->assertOk();
        foreach ([OrderStatus::Delivered, OrderStatus::Cancelled] as $status) {
            $this->order->forceFill(['status' => $status])->save();
            $this->send($this->client, 'Otra cosa', 'mensaje-dos')->assertConflict();
            $this->getJson($this->url())->assertOk()->assertJsonPath('is_open', false)->assertJsonCount(1, 'messages');
        }
        $this->order->forceFill(['status' => OrderStatus::Ready, 'courier_id' => null])->save();
        $this->send($this->client, 'Hola', 'mensaje-tres')->assertNotFound();
    }

    public function test_a_new_courier_does_not_see_the_previous_conversation(): void
    {
        $this->send($this->client, 'Para Carlos')->assertOk();
        $new = User::factory()->courier()->create();
        $this->order->forceFill(['courier_id' => $new->id])->save();

        Sanctum::actingAs($new);
        $this->getJson($this->url())->assertOk()->assertJsonCount(0, 'messages');
        Sanctum::actingAs($this->courier);
        $this->getJson($this->url())->assertNotFound();
    }

    #[DataProvider('phones')]
    public function test_phone_numbers_are_not_sent(string $body): void
    {
        $this->send($this->client, $body)->assertUnprocessable()->assertJsonValidationErrors('body');
        $this->assertDatabaseCount('order_messages', 0);
    }

    public static function phones(): array
    {
        return [['70123456'], ['Llamame al 7012-3456'], ['+503 7012 3456'], ['7 0 1 2 3 4 5 6'],
            ['7.0.1.2.3.4.5.6'], ['(70) 12 - 34 - 56'], ['٧٠١٢٣٤٥٦']];
    }

    #[DataProvider('normalNumbers')]
    public function test_everyday_numbers_are_sent(string $body): void
    {
        $this->send($this->client, $body)->assertOk();
    }

    public static function normalNumbers(): array
    {
        return [['Casa 14, pasaje 3, a las 7:45'], ['Pago con $20.00, son $17.25'], ['Es el pedido #12345']];
    }

    public function test_the_admin_reads_the_chat_and_closes_it(): void
    {
        $this->send($this->courier, '<b>Dame tu número</b>')->assertOk();
        $this->report($this->client, 'otra')->assertUnprocessable();
        $this->report($this->client)->assertOk();
        $report = OrderReport::query()->sole();
        $this->assertSame($this->courier->id, $report->reported_id);

        $this->actingAs($this->client, 'web')->get(route('admin.reports.index'))->assertForbidden();
        $this->actingAs(User::factory()->admin()->create(), 'web');
        $this->get(route('admin.dashboard'))->assertOk()->assertSee('Hay 1 reporte sin revisar.');
        $this->get(route('admin.reports.index'))->assertOk()->assertSee('Me escribió feo')->assertSee('Carlos Mejía');
        $this->get(route('admin.orders.show', $this->order))->assertOk()
            ->assertSee('<b>Dame tu número</b>')->assertDontSee('<b>Dame tu número</b>', false);
        $this->post(route('admin.reports.resolve', $report))->assertRedirect();
        $this->assertNotNull($report->fresh()->resolved_at);
        $this->get(route('admin.dashboard'))->assertDontSee('sin revisar');
    }

    public function test_a_second_report_is_also_saved(): void
    {
        $this->report($this->client, 'other')->assertOk();
        OrderReport::query()->update(['resolved_at' => now()]);
        $this->report($this->client, 'threat')->assertOk();
        $this->assertDatabaseHas('order_reports', ['reason' => 'threat', 'resolved_at' => null]);
        $this->assertDatabaseCount('order_reports', 2);
    }

    public function test_a_report_reaches_the_person_who_wrote_and_nobody_else(): void
    {
        $this->send($this->courier, 'Mensaje feo')->assertOk();
        $new = User::factory()->courier()->create();
        $this->order->forceFill(['courier_id' => $new->id])->save();

        $this->report($this->client)->assertOk();
        $this->assertSame($this->courier->id, OrderReport::query()->sole()->reported_id);
        foreach ([$this->owner, $this->client, User::factory()->courier()->create()] as $stranger) {
            $this->report($this->client, reported: $stranger)->assertJsonValidationErrors('reported_id');
        }
        $this->report($new, reported: $this->courier)->assertJsonValidationErrors('reported_id');
        $this->assertDatabaseCount('order_reports', 1);
    }

    public function test_old_chats_are_deleted_unless_a_report_is_open(): void
    {
        $this->send($this->client, 'Viejo')->assertOk();
        $this->report($this->client)->assertOk();
        $this->travel(OrderMessage::RETENTION_DAYS + 1)->days();
        $this->send($this->client, 'Nuevo', 'mensaje-dos')->assertOk();

        $this->artisan('chat:prune')->assertSuccessful();
        $this->assertDatabaseCount('order_messages', 2);

        OrderReport::query()->update(['resolved_at' => now()]);
        $this->artisan('chat:prune')->assertSuccessful();
        $this->assertSame(['Nuevo'], OrderMessage::query()->pluck('body')->all());
    }

    public function test_deleting_the_account_deletes_its_chats(): void
    {
        $this->send($this->client, 'Hola')->assertOk();
        $this->order->forceFill(['status' => OrderStatus::Delivered])->save();
        $this->assertTrue(AccountEraser::erase($this->client));
        $this->assertDatabaseCount('order_messages', 0);
        Sanctum::actingAs($this->courier);
        $this->getJson($this->url())->assertOk()->assertJsonPath('other_name', 'Cliente');
    }

    public function test_writing_too_fast_is_stopped_without_blocking_the_reading(): void
    {
        for ($i = 0; $i < 20; $i++) {
            $this->send($this->client, 'Hola', "mensaje-{$i}")->assertOk();
        }
        $this->send($this->client, 'Hola', 'mensaje-extra')->assertTooManyRequests();
        $this->getJson($this->url())->assertOk();
    }
}
