<?php

namespace Tests\Feature;

use App\Mail\PasswordCode;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use Tests\TestCase;

class PasswordRecoveryTest extends TestCase
{
    use DatabaseMigrations;

    protected function setUp(): void
    {
        parent::setUp();
        Mail::fake();
    }

    private function codeFor(User $user): string
    {
        $this->postJson('/api/password/code', ['email' => $user->email])->assertOk();

        return Mail::sent(PasswordCode::class)->last()->code;
    }

    private function reset(User $user, string $code, string $password = 'clave-nueva')
    {
        return $this->postJson('/api/password/reset', [
            'email' => $user->email, 'code' => $code, 'password' => $password,
        ]);
    }

    public function test_code_changes_the_password_closes_other_sessions_and_works_once(): void
    {
        $user = User::factory()->create();
        $user->createToken('otro-telefono');
        $code = $this->codeFor($user);
        Mail::assertSent(PasswordCode::class, fn ($mail) => $mail->hasTo($user->email)
            && str_contains($mail->render(), $code));
        $this->assertStringNotContainsString($code, DB::table('password_reset_tokens')->value('token'));

        $this->reset($user, $code)->assertOk()
            ->assertJsonStructure(['token', 'user'])->assertJsonPath('user.id', $user->id);

        $this->assertTrue(Hash::check('clave-nueva', $user->fresh()->password));
        $this->assertSame(1, $user->tokens()->count());
        $this->reset($user, $code, 'otra-clave')->assertJsonValidationErrors('code');
        $this->assertTrue(Hash::check('clave-nueva', $user->fresh()->password));
    }

    public function test_five_wrong_attempts_kill_the_code_until_a_new_one_is_sent(): void
    {
        $user = User::factory()->create();
        $code = $this->codeFor($user);
        $wrong = $code === '111111' ? '222222' : '111111';
        for ($i = 0; $i < 5; $i++) {
            $this->reset($user, $wrong)->assertJsonValidationErrors('code');
        }
        $this->reset($user, $code)->assertJsonValidationErrors('code');
        $this->travel(61)->seconds();
        $this->reset($user, $this->codeFor($user))->assertOk();
    }

    public function test_code_expires_after_fifteen_minutes(): void
    {
        $user = User::factory()->create();
        $code = $this->codeFor($user);
        $this->travel(16)->minutes();
        $this->reset($user, $code)->assertJsonValidationErrors('code');
    }

    public function test_unknown_admin_and_inactive_accounts_get_the_same_answer_but_no_mail(): void
    {
        $known = $this->postJson('/api/password/code', ['email' => User::factory()->create()->email]);
        Mail::assertSentCount(1);
        $inactive = User::factory()->create();
        $inactive->forceFill(['is_active' => false])->save();
        foreach (['nadie@example.com', User::factory()->admin()->create()->email, $inactive->email] as $email) {
            $this->postJson('/api/password/code', ['email' => $email])
                ->assertOk()->assertExactJson($known->json());
        }
        Mail::assertSentCount(1);
    }

    public function test_capital_letters_in_the_email_are_the_same_account(): void
    {
        $this->postJson('/api/register', ['name' => 'Ana', 'email' => 'Ana@Example.com',
            'password' => 'clave-vieja', 'password_confirmation' => 'clave-vieja'])
            ->assertCreated()->assertJsonPath('user.email', 'ana@example.com');
        $this->postJson('/api/register', ['name' => 'Otra', 'email' => 'ANA@example.com',
            'password' => 'clave-vieja', 'password_confirmation' => 'clave-vieja'])
            ->assertJsonValidationErrors('email');
        $this->postJson('/api/login', ['email' => 'ANA@example.com', 'password' => 'clave-vieja'])->assertOk();
        $this->postJson('/api/password/code', ['email' => 'ANA@example.com'])->assertOk();
        Mail::assertSent(PasswordCode::class, fn ($mail) => $mail->hasTo('ana@example.com'));
    }

    public function test_asking_again_too_soon_is_rejected_in_spanish(): void
    {
        $user = User::factory()->create();
        $this->codeFor($user);
        $this->postJson('/api/password/code', ['email' => strtoupper($user->email)])->assertTooManyRequests()
            ->assertJsonPath('message', 'Pediste varios códigos. Esperá un momento y probá de nuevo.');
        Mail::assertSentCount(1);
    }
}
