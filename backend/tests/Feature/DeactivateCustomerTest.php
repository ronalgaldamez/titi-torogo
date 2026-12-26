<?php

namespace Tests\Feature;

use App\Models\OrderReport;
use App\Models\User;
use App\Support\AccountEraser;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class DeactivateCustomerTest extends TestCase
{
    use DatabaseMigrations;

    private function order(User $customer, string $status): int
    {
        $restaurant = DB::table('restaurants')->insertGetId([
            'user_id' => User::factory()->restaurant()->create()->id,
            'name' => 'Local', 'address' => 'Centro', 'phone' => '70000000',
            'latitude' => 14.1, 'longitude' => -89.1,
        ]);

        return DB::table('orders')->insertGetId([
            'user_id' => $customer->id, 'restaurant_id' => $restaurant, 'status' => $status,
            'delivery_address' => 'Calle 1', 'delivery_latitude' => 14.2, 'delivery_longitude' => -89.2,
            'subtotal' => '3.00', 'delivery_fee' => '2.00', 'courier_fee' => '1.50',
            'platform_fee' => '0.50', 'total' => '5.00', 'idempotency_key' => fake()->uuid(),
        ]);
    }

    public function test_deactivating_closes_the_session_and_activating_lets_the_customer_back(): void
    {
        $customer = User::factory()->create();
        $customer->createToken('app');
        $page = route('admin.customers.show', $customer);
        $toggle = route('admin.customers.toggle', $customer);
        $login = ['email' => $customer->email, 'password' => 'password', 'device_name' => 'web'];
        $this->actingAs(User::factory()->admin()->create());

        $this->from($page)->post($toggle, ['active' => 0])->assertRedirect($page)->assertSessionHas('status');
        $this->assertEquals(false, $customer->refresh()->is_active);
        $this->assertSame(0, $customer->tokens()->count());
        $this->get(route('admin.customers.index'))->assertSee('Desactivado');
        $this->postJson('/api/login', $login)->assertUnprocessable();

        // Una página vieja que todavía dice «Desactivar» no la reactiva.
        $this->post($toggle, ['active' => 0]);
        $this->assertEquals(false, $customer->refresh()->is_active);
        $this->get($page)->assertSee('name="active" value="1"', false);

        $this->post($toggle, ['active' => 1]);
        $this->assertEquals(true, $customer->refresh()->is_active);
        $this->postJson('/api/login', $login)->assertOk();
    }

    public function test_an_order_in_progress_blocks_it_and_the_reports_page_links_the_account(): void
    {
        $customer = User::factory()->create();
        $order = $this->order($customer, 'picked_up');
        $report = OrderReport::create(['order_id' => $order, 'reported_id' => $customer->id,
            'reporter_id' => User::factory()->courier()->create()->id, 'reason' => 'harassment']);
        $this->actingAs(User::factory()->admin()->create());

        $this->get(route('admin.reports.index'))->assertSee(route('admin.customers.show', $report->reported));
        $this->post(route('admin.customers.toggle', $customer), ['active' => 0])->assertSessionHas('error');
        $this->assertEquals(true, $customer->refresh()->is_active);

        DB::table('orders')->update(['status' => 'cancelled']);
        $this->post(route('admin.customers.toggle', $customer), ['active' => 0])->assertSessionHas('status');
        $this->assertEquals(false, $customer->refresh()->is_active);
    }

    public function test_only_the_admin_changes_it_and_only_on_existing_customers(): void
    {
        $customer = User::factory()->create();
        $toggle = route('admin.customers.toggle', $customer);
        $this->post($toggle, ['active' => 0])->assertRedirect(route('login'));
        $this->assertEquals(true, $customer->refresh()->is_active);

        $this->actingAs(User::factory()->admin()->create());
        $this->post(route('admin.customers.toggle', User::factory()->courier()->create()), ['active' => 0])->assertNotFound();
        AccountEraser::erase($customer);
        $this->post($toggle, ['active' => 1])->assertNotFound();
        $this->get(route('admin.customers.show', $customer))->assertOk()->assertSee('eliminó su cuenta');

        // Registrarse con un correo así no protege a nadie de ser desactivado.
        $trick = User::factory()->create(['email' => 'yo@torogo.invalid']);
        $this->post(route('admin.customers.toggle', $trick), ['active' => 0])->assertSessionHas('status');
        $this->assertEquals(false, $trick->refresh()->is_active);
    }

    public function test_a_request_already_inside_cannot_order_after_deactivation(): void
    {
        $customer = User::factory()->create();
        $this->withToken($customer->createToken('app')->plainTextToken);
        $customer->forceFill(['is_active' => false])->save();
        // Comparte el candado con la creación del pedido.
        $this->postJson('/api/orders/recover', ['idempotency_key' => fake()->uuid()])->assertForbidden();
    }
}
