<?php

namespace Tests\Feature;

use App\Mail\PasswordCode;
use App\Models\User;
use App\Support\TwoFactor;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use Tests\TestCase;

class AdminTwoFactorTest extends TestCase
{
    use DatabaseMigrations;

    private const SECRET = 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ';

    private User $admin;

    protected function setUp(): void
    {
        parent::setUp();
        Mail::fake();
        $this->freezeTime();
        $this->admin = User::factory()->admin()->create();
    }

    /** @return list<string> los códigos de respaldo */
    private function activate(): array
    {
        $codes = TwoFactor::enable($this->admin, self::SECRET, $this->appCode());
        $this->travel(30)->seconds();

        return $codes;
    }

    private function appCode(): string
    {
        return TwoFactor::code(self::SECRET, intdiv(now()->timestamp, 30));
    }

    private function wrong(string $code): string
    {
        return $code === '111111' ? '222222' : '111111';
    }

    private function login()
    {
        return $this->post('/admin/login', ['email' => $this->admin->email, 'password' => 'password']);
    }

    private function mailCode(): string
    {
        $this->post('/admin/olvide', ['email' => $this->admin->email])->assertRedirect('/admin/contrasena-nueva');

        return Mail::sent(PasswordCode::class)->last()->code;
    }

    private function resetPassword(string $mailCode, string $code)
    {
        return $this->post('/admin/contrasena-nueva', [
            'mail_code' => $mailCode, 'code' => $code,
            'password' => 'una clave bien larga', 'password_confirmation' => 'una clave bien larga',
        ]);
    }

    /** Los valores de la norma RFC 6238: los mismos que calcula cualquier app de códigos. */
    public function test_codes_match_the_standard(): void
    {
        foreach ([59 => '287082', 1111111109 => '081804', 1234567890 => '005924', 20000000000 => '353130'] as $time => $code) {
            $this->assertSame($code, TwoFactor::code(self::SECRET, intdiv($time, 30)));
        }
    }

    public function test_admin_activates_it_and_the_secret_is_stored_encrypted(): void
    {
        $this->actingAs($this->admin)->get('/admin')->assertOk()->assertSee('Activar la app de códigos');
        $page = $this->get('/admin/seguridad')->assertOk()->assertSee('<svg', false);
        $secret = $page->viewData('secret');
        $this->assertSame($secret, $this->get('/admin/seguridad')->viewData('secret'));
        $code = TwoFactor::code($secret, intdiv(now()->timestamp, 30));

        $this->post('/admin/seguridad', ['code' => $this->wrong($code)])->assertSessionHasErrors('code');
        $this->assertNull($this->admin->fresh()->two_factor_secret);

        $codes = $this->post('/admin/seguridad', ['code' => $code])->assertOk()->viewData('codes');
        $this->assertCount(8, $codes);
        $this->assertSame($secret, $this->admin->fresh()->two_factor_secret);
        $stored = DB::table('users')->find($this->admin->id);
        $this->assertStringNotContainsString($secret, $stored->two_factor_secret);
        $this->assertStringNotContainsString($codes[0], $stored->two_factor_recovery_codes);
        $this->actingAs($this->admin->fresh())->get('/admin/seguridad')->assertOk()->assertSee('quedan 8 códigos')->assertDontSee($codes[0]);
        $this->get('/admin')->assertDontSee('Activar la app de códigos');
    }

    public function test_password_alone_does_not_open_the_panel_and_a_code_works_once(): void
    {
        $this->activate();
        $this->get('/admin/codigo')->assertRedirect('/admin/login');
        $this->login()->assertRedirect('/admin/codigo');
        $this->assertGuest();
        $this->get('/admin')->assertRedirect('/admin/login');

        $code = $this->appCode();
        $this->post('/admin/codigo', ['code' => $this->wrong($code)])->assertSessionHasErrors('code');
        $this->assertGuest();
        $this->post('/admin/codigo', ['code' => $code])->assertRedirect();
        $this->assertAuthenticatedAs($this->admin);

        $this->post('/admin/logout');
        $this->login();
        $this->post('/admin/codigo', ['code' => $code])->assertSessionHasErrors('code');
        $this->assertGuest();
    }

    public function test_recovery_code_works_once(): void
    {
        $code = $this->activate()[3];
        $this->login();
        $this->post('/admin/codigo', ['code' => $code])->assertRedirect();
        $this->assertAuthenticatedAs($this->admin);
        $this->assertCount(7, $this->admin->fresh()->two_factor_recovery_codes);

        $this->post('/admin/logout');
        $this->login();
        $this->post('/admin/codigo', ['code' => $code])->assertSessionHasErrors('code');
    }

    public function test_five_wrong_codes_block_even_the_right_one_and_the_step_expires(): void
    {
        $this->activate();
        $this->login();
        for ($i = 0; $i < 5; $i++) {
            $this->post('/admin/codigo', ['code' => 'nada']);
        }
        $this->post('/admin/codigo', ['code' => $this->appCode()])->assertSessionHasErrors('code');
        $this->assertGuest();

        $this->travel(16)->minutes();
        $this->post('/admin/codigo', ['code' => $this->appCode()])->assertRedirect('/admin/login');
        $this->login();
        $this->post('/admin/codigo', ['code' => $this->appCode()])->assertRedirect();
        $this->assertAuthenticatedAs($this->admin);
    }

    public function test_forgotten_password_needs_both_codes_and_a_wrong_one_does_not_spend_the_other(): void
    {
        $backup = $this->activate()[0];
        // Pedir códigos desde la app no le gasta los intentos al panel.
        $this->postJson('/api/password/code', ['email' => $this->admin->email])->assertOk();
        $mailCode = $this->mailCode();
        $this->get('/admin/contrasena-nueva')->assertOk();

        $this->resetPassword($mailCode, 'nada')->assertSessionHasErrors('code');
        $this->resetPassword($this->wrong($mailCode), $backup)->assertSessionHasErrors('code');
        $this->assertTrue(Hash::check('password', $this->admin->fresh()->password));
        $this->assertCount(8, $this->admin->fresh()->two_factor_recovery_codes);
        // El código del panel no sirve en la app, que no pide el segundo paso.
        $this->postJson('/api/password/reset', [
            'email' => $this->admin->email, 'code' => $mailCode, 'password' => 'otra clave larga',
        ])->assertJsonValidationErrors('code');

        $this->resetPassword($mailCode, $backup)->assertRedirect('/admin');
        $this->assertAuthenticatedAs($this->admin);
        $this->assertTrue(Hash::check('una clave bien larga', $this->admin->fresh()->password));
        $this->assertDatabaseCount('password_reset_tokens', 0);
    }

    public function test_no_mail_without_the_app_active_or_for_other_people(): void
    {
        $this->post('/admin/olvide', ['email' => $this->admin->email])->assertRedirect('/admin/contrasena-nueva');
        $this->post('/admin/olvide', ['email' => User::factory()->create()->email])->assertRedirect('/admin/contrasena-nueva');
        $this->resetPassword('123456', '123456')->assertSessionHasErrors('code');
        Mail::assertNothingSent();

        $this->from('/admin/olvide')->post('/admin/olvide', ['email' => $this->admin->email])
            ->assertRedirect('/admin/olvide')->assertSessionHasErrors('email');
    }

    public function test_changing_the_password_closes_the_other_sessions(): void
    {
        $this->login();
        $this->get('/admin')->assertOk();
        $this->admin->fresh()->replacePassword('una clave bien larga');
        Auth::forgetGuards();

        $this->get('/admin')->assertRedirect('/admin/login');
    }

    public function test_activating_it_closes_what_was_already_open(): void
    {
        $login = $this->post('/admin/login', ['email' => $this->admin->email, 'password' => 'password', 'remember' => 1]);
        $remembered = collect($login->headers->getCookies())
            ->first(fn ($cookie) => str_starts_with($cookie->getName(), 'remember_web'));
        $this->assertNotNull($remembered);
        $visit = function () use ($remembered) {
            Auth::forgetGuards();
            $this->flushSession();

            return $this->withUnencryptedCookie($remembered->getName(), $remembered->getValue())->get('/admin');
        };
        $visit()->assertOk();
        DB::table('sessions')->insert([
            'id' => 'telefono-perdido', 'user_id' => $this->admin->id, 'payload' => '', 'last_activity' => now()->timestamp,
        ]);

        $this->activate();

        $visit()->assertRedirect('/admin/login');
        $this->assertDatabaseMissing('sessions', ['id' => 'telefono-perdido']);
    }

    public function test_the_app_does_not_confirm_the_admin_password(): void
    {
        $this->postJson('/api/login', ['email' => $this->admin->email, 'password' => 'password'])
            ->assertUnprocessable()->assertJsonPath('errors.email.0', 'Las credenciales no coinciden.');
        $this->assertSame(0, $this->admin->tokens()->count());
    }

    public function test_changing_phone_needs_a_code(): void
    {
        $this->activate();
        $this->actingAs($this->admin->fresh());
        $this->delete('/admin/seguridad', ['code' => 'nada'])->assertSessionHasErrors('code');
        $this->assertNotNull($this->admin->fresh()->two_factor_secret);
        $this->delete('/admin/seguridad', ['code' => $this->appCode()])->assertRedirect('/admin/seguridad');
        $this->assertNull($this->admin->fresh()->two_factor_secret);
    }

    public function test_server_command_changes_the_password_and_can_turn_it_off(): void
    {
        $this->activate();
        $this->artisan('admin:clave')
            ->expectsQuestion("Contraseña nueva para {$this->admin->email} (no se va a ver)", 'corta')
            ->assertFailed();
        // Aunque ya no se pueda descifrar, el comando saca del apuro.
        DB::table('users')->where('id', $this->admin->id)->update(['two_factor_secret' => 'otra llave']);
        $this->artisan('admin:clave')
            ->expectsQuestion("Contraseña nueva para {$this->admin->email} (no se va a ver)", 'una clave bien larga')
            ->expectsQuestion('Escribila otra vez', 'una clave bien larga')
            ->expectsConfirmation('¿También perdiste el teléfono y los códigos de respaldo?', 'yes')
            ->assertSuccessful();

        $this->assertTrue(Hash::check('una clave bien larga', $this->admin->fresh()->password));
        $this->assertNull($this->admin->fresh()->two_factor_secret);
    }
}
