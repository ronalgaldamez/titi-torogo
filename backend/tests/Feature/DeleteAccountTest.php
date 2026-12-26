<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class DeleteAccountTest extends TestCase
{
    use DatabaseMigrations;

    private function customer(string $orderStatus): User
    {
        $user = User::factory()->create(['email' => 'ana@example.com', 'name' => 'Ana']);
        $user->forceFill(['phone' => '70001234'])->save();
        $restaurant = DB::table('restaurants')->insertGetId([
            'user_id' => User::factory()->restaurant()->create()->id,
            'name' => 'Local', 'address' => 'Centro', 'phone' => '70000000',
            'latitude' => 14.1, 'longitude' => -89.1,
        ]);
        $address = $user->addresses()->create([
            'label' => 'Casa', 'address' => 'Calle 1', 'reference' => 'Portón',
            'latitude' => 14.2, 'longitude' => -89.2,
        ]);
        $user->addresses()->create(['label' => 'Vieja', 'address' => 'Calle 2',
            'latitude' => 14.2, 'longitude' => -89.2])->delete();
        DB::table('orders')->insert([
            'user_id' => $user->id, 'restaurant_id' => $restaurant, 'address_id' => $address->id,
            'status' => $orderStatus, 'delivery_address' => 'Calle 1', 'delivery_reference' => 'Portón',
            'delivery_latitude' => 14.2, 'delivery_longitude' => -89.2, 'notes' => 'Tocar el timbre',
            'subtotal' => '3.00', 'delivery_fee' => '2.00', 'courier_fee' => '1.50',
            'platform_fee' => '0.50', 'total' => '5.00', 'idempotency_key' => fake()->uuid(),
        ]);

        return $user;
    }

    private function erase(User $user, string $password = 'password')
    {
        return $this->withToken($user->createToken('app')->plainTextToken)
            ->postJson('/api/me/delete', ['password' => $password]);
    }

    public function test_deleting_removes_personal_data_and_keeps_the_money(): void
    {
        $user = $this->customer('delivered');
        $this->erase($user)->assertOk();

        $user->refresh();
        $this->assertSame('Cuenta eliminada', $user->name);
        $this->assertNull($user->phone);
        $this->assertSame(0, $user->tokens()->count());
        $this->assertDatabaseCount('addresses', 0);
        $this->assertDatabaseMissing('users', ['email' => 'ana@example.com']);
        $order = DB::table('orders')->sole();
        $this->assertSame('Dirección eliminada', $order->delivery_address);
        $this->assertNull($order->delivery_reference);
        $this->assertNull($order->notes);
        $this->assertNull($order->address_id);
        $this->assertEquals(0, $order->delivery_latitude);
        $this->assertEquals(5, $order->total);

        $this->postJson('/api/login', ['email' => 'ana@example.com', 'password' => 'password'])
            ->assertUnprocessable();
        // El correo queda libre para una cuenta nueva.
        $this->postJson('/api/register', ['name' => 'Ana', 'email' => 'ana@example.com',
            'password' => 'clave-nueva', 'password_confirmation' => 'clave-nueva'])->assertCreated();
    }

    public function test_active_order_or_wrong_password_change_nothing(): void
    {
        $user = $this->customer('picked_up');
        $this->erase($user, 'incorrecta')->assertUnprocessable()
            ->assertJsonPath('errors.password.0', 'Esa no es tu contraseña.');
        $this->erase($user)->assertConflict();
        $this->assertSame('Ana', $user->fresh()->name);
        $this->assertDatabaseHas('orders', ['delivery_address' => 'Calle 1']);
    }

    public function test_other_requests_do_not_use_up_the_delete_attempts(): void
    {
        $user = $this->customer('delivered');
        $token = $user->createToken('app')->plainTextToken;
        for ($i = 0; $i < 6; $i++) {
            $this->withToken($token)->patchJson('/api/me', ['name' => 'Ana', 'phone' => null])->assertOk();
        }
        for ($i = 0; $i < 5; $i++) {
            $this->erase($user, 'incorrecta')->assertUnprocessable();
        }
        $this->erase($user)->assertTooManyRequests()
            ->assertJsonPath('message', 'Probaste varias veces. Esperá un minuto y volvé a intentar.');
    }

    public function test_only_customers_delete_their_account(): void
    {
        $courier = User::factory()->courier()->create();
        $this->erase($courier)->assertForbidden();
        $this->assertSame($courier->email, $courier->fresh()->email);
    }
}
