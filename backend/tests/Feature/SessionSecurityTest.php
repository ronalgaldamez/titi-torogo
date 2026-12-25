<?php

namespace Tests\Feature;

use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class SessionSecurityTest extends TestCase
{
    use DatabaseMigrations;

    private function login(User $user, string $password = 'password')
    {
        return $this->postJson('/api/login', ['email' => $user->email, 'password' => $password]);
    }

    private function restaurantFor(User $owner, bool $active = true): Restaurant
    {
        $id = DB::table('restaurants')->insertGetId([
            'user_id' => $owner->id, 'name' => 'Local', 'address' => 'Centro',
            'phone' => '70000000', 'latitude' => 14.1, 'longitude' => -89.1,
            'prep_time_minutes' => 30, 'is_open' => true, 'is_active' => $active,
        ]);

        return Restaurant::findOrFail($id);
    }

    public function test_deactivated_courier_cannot_log_in_but_wrong_password_keeps_generic_message(): void
    {
        $courier = User::factory()->courier()->create();
        $courier->forceFill(['is_active' => false])->save();

        $this->login($courier, 'incorrecta')->assertUnprocessable()
            ->assertJsonPath('errors.email.0', 'Las credenciales no coinciden.');
        $this->login($courier)->assertUnprocessable()
            ->assertJsonPath('errors.email.0', 'Tu cuenta está desactivada. Hablá con el administrador de ToroGo.');
        $this->assertSame(0, $courier->tokens()->count());
    }

    public function test_owner_of_deactivated_restaurant_cannot_log_in(): void
    {
        $owner = User::factory()->restaurant()->create();
        $this->restaurantFor($owner, active: false);

        $this->login($owner)->assertUnprocessable()->assertJsonValidationErrors('email');
        $this->assertSame(0, $owner->tokens()->count());
    }

    public function test_active_accounts_still_log_in(): void
    {
        $owner = User::factory()->restaurant()->create();
        $this->restaurantFor($owner);

        $this->login(User::factory()->courier()->create())->assertOk()->assertJsonStructure(['token']);
        $this->login($owner)->assertOk()->assertJsonStructure(['token']);
        $this->login(User::factory()->create())->assertOk()->assertJsonStructure(['token']);
    }

    public function test_deactivating_a_courier_revokes_every_session(): void
    {
        $courier = User::factory()->courier()->create();
        $token = $this->login($courier)->json('token');
        $this->login($courier);
        $this->assertSame(2, $courier->tokens()->count());

        $this->actingAs(User::factory()->admin()->create(), 'web')
            ->post(route('admin.couriers.toggle', $courier))->assertRedirect();

        $this->assertSame(0, $courier->tokens()->count());
        $this->app['auth']->forgetGuards();
        $this->withToken($token)->getJson('/api/me')->assertUnauthorized();
    }

    public function test_reactivating_a_courier_does_not_touch_other_users_tokens(): void
    {
        $courier = User::factory()->courier()->create();
        $courier->forceFill(['is_active' => false])->save();
        $other = User::factory()->create();
        $other->createToken('app-movil');

        $this->actingAs(User::factory()->admin()->create(), 'web')
            ->post(route('admin.couriers.toggle', $courier))->assertRedirect();

        $this->assertTrue((bool) $courier->fresh()->is_active);
        $this->assertSame(1, $other->tokens()->count());
    }

    public function test_deactivating_a_restaurant_revokes_its_owner_sessions(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurantFor($owner);
        $owner->createToken('app-movil');

        $this->actingAs(User::factory()->admin()->create(), 'web')
            ->post(route('admin.restaurants.toggle', $restaurant))->assertRedirect();

        $this->assertSame(0, $owner->tokens()->count());
    }

    public function test_expired_tokens_are_pruned_and_recent_ones_kept(): void
    {
        $user = User::factory()->create();
        $user->createToken('viejo');
        $user->createToken('nuevo');
        DB::table('personal_access_tokens')->where('name', 'viejo')
            ->update(['created_at' => now()->subMinutes((int) config('sanctum.expiration') + 60 * 25)]);

        $this->artisan('sanctum:prune-expired', ['--hours' => 24])->assertSuccessful();

        $this->assertSame(['nuevo'], $user->tokens()->pluck('name')->all());
    }
}
