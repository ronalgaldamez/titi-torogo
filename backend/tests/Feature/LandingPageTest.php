<?php

namespace Tests\Feature;

use App\Models\LandingPage;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class LandingPageTest extends TestCase
{
    use DatabaseMigrations;

    private function data(): array
    {
        return ['content' => LandingPage::defaults()];
    }

    private function image(string $name = 'portada.png'): UploadedFile
    {
        return UploadedFile::fake()->createWithContent($name, base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j1ioAAAAASUVORK5CYII='));
    }

    public function test_public_page_has_defaults_working_links_and_does_not_create_settings_on_read(): void
    {
        $this->get('/')->assertOk()->assertSee('Lo bueno')->assertSee('Tres pasos y a comer')
            ->assertSee(route('web.order'), false)->assertSee(route('web.order', ['mapa' => 1]), false)
            ->assertSee('images/landing/pupusas-banner.webp', false)
            ->assertSee('Google Play')->assertSee('Desarrollado por Yerba Digital')
            ->assertSee('mailto:torogoappsv@gmail.com', false)
            ->assertDontSee('Restaurantes de la zona');
        $this->assertDatabaseCount('landing_pages', 0);
        $this->get('/web/imagenes/hero')->assertNotFound();
        $this->get('/web/imagenes/invalid')->assertNotFound();
    }

    public function test_saved_empty_contact_uses_default_and_custom_contact_is_preserved(): void
    {
        $page = new LandingPage;
        $page->content = ['contact_email' => null];
        $this->assertSame('torogoappsv@gmail.com', $page->texts()['contact_email']);
        $page->content = ['contact_email' => 'soporte@example.com'];
        $this->assertSame('soporte@example.com', $page->texts()['contact_email']);
    }

    public function test_legal_documents_are_public_and_linked_from_the_landing(): void
    {
        foreach (['privacidad', 'terminos', 'cookies'] as $document) {
            $url = route('landing.legal', $document);
            $this->get('/')->assertOk()->assertSee($url, false);
            $this->get($url)->assertOk()->assertSee('Borrador para revisión')
                ->assertSee('Francisco Ronal Galdamez Funes')
                ->assertSee('mailto:torogoappsv@gmail.com', false);
        }
        $this->get('/informacion/privacidad')->assertSee('Ubicación para disponibilidad y entregas')
            ->assertSee('Mientras el motorista mantiene Disponible activado')
            ->assertSee('no ven el teléfono de los demás');
        $this->get('/informacion/terminos')->assertSee('cinco minutos')->assertSee('Tejutla');
        $this->get('/informacion/cookies')->assertSee('XSRF-TOKEN')->assertSee('ni guarda consentimiento');
        // Google Play pide esta página para poder publicar la app.
        $this->get('/informacion/eliminar-cuenta')->assertOk()->assertDontSee('Borrador para revisión')
            ->assertSee('Eliminar mi cuenta')->assertSee('mailto:torogoappsv@gmail.com', false);
        $this->get('/informacion/invalido')->assertNotFound();
        $this->assertDatabaseCount('landing_pages', 0);
    }

    public function test_only_admin_can_read_and_publish_the_landing_editor(): void
    {
        $this->withoutVite();
        $this->get('/admin/pagina-web')->assertRedirect('/admin/login');
        $this->put('/admin/pagina-web', $this->data())->assertRedirect('/admin/login');
        foreach (['client', 'restaurant', 'courier'] as $role) {
            $user = $role === 'client' ? User::factory()->create() : User::factory()->{$role}()->create();
            $this->actingAs($user);
            $this->get('/admin/pagina-web')->assertForbidden();
            $this->put('/admin/pagina-web', $this->data())->assertForbidden();
        }
        $this->assertDatabaseCount('landing_pages', 0);
        $this->actingAs(User::factory()->admin()->create());
        $this->get('/admin/pagina-web')->assertOk()->assertSee('Guardar y publicar');
    }

    public function test_admin_edits_persist_and_public_output_escapes_html(): void
    {
        $this->actingAs(User::factory()->admin()->create());
        $data = $this->data();
        $data['content']['hero_title'] = "De aquí\npara vos";
        $data['content']['story_text'] = '<script>alert("test")</script>';
        $data['content']['contact_email'] = 'equipo@example.com';
        $this->put('/admin/pagina-web', $data)->assertSessionHasNoErrors()->assertRedirect('/admin/pagina-web');
        $this->assertSame("De aquí\npara vos", LandingPage::current()->content['hero_title']);
        $this->get('/')->assertOk()->assertSee('De aquí')->assertSee(e($data['content']['story_text']), false)
            ->assertDontSee($data['content']['story_text'], false)->assertSee('mailto:equipo@example.com', false);
        $this->put('/admin/pagina-web', $data)->assertSessionHasNoErrors();
        $this->assertDatabaseCount('landing_pages', 1);
    }

    public function test_invalid_content_and_unsafe_uploads_leave_existing_page_unchanged(): void
    {
        Storage::fake('public');
        $this->actingAs(User::factory()->admin()->create());
        $this->put('/admin/pagina-web', $this->data())->assertSessionHasNoErrors();
        $original = LandingPage::current()->content;
        foreach (['', str_repeat('x', 1201), ['unexpected']] as $title) {
            $data = $this->data();
            $data['content']['hero_title'] = $title;
            $this->put('/admin/pagina-web', $data)->assertSessionHasErrors('content.hero_title');
        }
        $data = $this->data();
        $data['content']['unknown'] = 'unexpected';
        $this->put('/admin/pagina-web', $data)->assertSessionHasErrors('content');
        $data = $this->data();
        $data['content']['contact_email'] = 'javascript:alert(1)';
        $this->put('/admin/pagina-web', $data)->assertSessionHasErrors('content.contact_email');
        $this->put('/admin/pagina-web', $this->data() + ['images' => ['hero' => UploadedFile::fake()->createWithContent('icon.svg', '<svg xmlns="http://www.w3.org/2000/svg"></svg>')]])
            ->assertSessionHasErrors('images.hero');
        $this->put('/admin/pagina-web', $this->data() + ['images' => ['hero' => UploadedFile::fake()->create('large.jpg', 4000, 'image/jpeg')]])
            ->assertSessionHasErrors('images.hero');
        $this->assertSame($original, LandingPage::current()->content);
        $this->assertSame([], Storage::disk('public')->allFiles());
    }

    public function test_images_can_be_uploaded_preserved_replaced_and_reset_independently(): void
    {
        Storage::fake('public');
        $this->actingAs(User::factory()->admin()->create());
        $this->put('/admin/pagina-web', $this->data() + ['images' => ['hero' => $this->image(), 'story' => $this->image('story.png')]])
            ->assertSessionHasNoErrors();
        $images = LandingPage::current()->images;
        Storage::disk('public')->assertExists($images['hero']);
        Storage::disk('public')->assertExists($images['story']);
        $this->get('/web/imagenes/hero')->assertOk()->assertHeader('Content-Type', 'image/png')->assertHeader('X-Content-Type-Options', 'nosniff');
        $this->put('/admin/pagina-web', $this->data())->assertSessionHasNoErrors();
        $this->assertSame($images, LandingPage::current()->images);
        $this->put('/admin/pagina-web', $this->data() + ['images' => ['hero' => $this->image('otra.png')]])->assertSessionHasNoErrors();
        $new = LandingPage::current()->images;
        $this->assertNotSame($images['hero'], $new['hero']);
        $this->assertSame($images['story'], $new['story']);
        Storage::disk('public')->assertMissing($images['hero']);
        Storage::disk('public')->assertExists($new['hero']);
        $this->put('/admin/pagina-web', $this->data() + ['remove_images' => ['hero' => true]])->assertSessionHasNoErrors();
        $this->assertNull(LandingPage::current()->images['hero']);
        Storage::disk('public')->assertMissing($new['hero']);
        Storage::disk('public')->assertExists($images['story']);
        $this->get('/')->assertOk()->assertSee('images/landing/pupusas-banner.webp', false);
    }

    public function test_story_image_is_independent_and_can_be_reset_without_changing_hero(): void
    {
        Storage::fake('public');
        $this->actingAs(User::factory()->admin()->create());
        $this->put('/admin/pagina-web', $this->data() + ['images' => [
            'hero' => $this->image('hero.png'), 'story' => $this->image('story.png'),
        ]])->assertSessionHasNoErrors();
        $images = LandingPage::current()->images;
        $this->get('/web/imagenes/story')->assertOk()->assertHeader('Content-Type', 'image/png');
        $this->put('/admin/pagina-web', $this->data() + ['remove_images' => ['story' => true]])
            ->assertSessionHasNoErrors();
        $this->assertSame($images['hero'], LandingPage::current()->images['hero']);
        Storage::disk('public')->assertExists($images['hero']);
        Storage::disk('public')->assertMissing($images['story']);
        $this->get('/')->assertOk()->assertSee('images/landing/cocina-local.webp', false);
    }

    public function test_uploaded_photos_are_served_small_upright_cached_and_deleted_with_the_original(): void
    {
        Storage::fake('public');
        $this->actingAs(User::factory()->admin()->create());
        // Foto de celular: 2000 × 1000 guardada acostada, con la nota EXIF «girar 90°».
        $jpeg = UploadedFile::fake()->image('celular.jpg', 2000, 1000)->getContent();
        $exif = "Exif\0\0MM\0*\0\0\0\x08\0\x01\x01\x12\0\x03\0\0\0\x01\0\x06\0\0\0\0\0\0";
        $photo = substr($jpeg, 0, 2)."\xFF\xE1".pack('n', strlen($exif) + 2).$exif.substr($jpeg, 2);
        $this->put('/admin/pagina-web', $this->data() + ['images' => ['hero' => UploadedFile::fake()->createWithContent('celular.jpg', $photo)]])
            ->assertSessionHasNoErrors();
        $path = LandingPage::current()->images['hero'];

        $response = $this->get('/web/imagenes/hero?w=900')->assertOk()->assertHeader('Content-Type', 'image/webp');
        $this->assertStringContainsString('max-age=31536000', $response->headers->get('Cache-Control'));
        $this->assertSame([900, 1800], array_slice(getimagesizefromstring($response->streamedContent()), 0, 2));
        // Un ancho inventado no crea archivos nuevos.
        $this->get('/web/imagenes/hero?w=901')->assertOk();
        $this->assertEqualsCanonicalizing([$path, "$path.900.webp", "$path.1600.webp"], Storage::disk('public')->files('landing'));
        $this->get('/')->assertSee('w=900 900w', false);

        $this->put('/admin/pagina-web', $this->data() + ['remove_images' => ['hero' => true]])->assertSessionHasNoErrors();
        $this->assertSame([], Storage::disk('public')->files('landing'));
    }

    public function test_a_photo_cut_by_a_full_disk_is_not_kept(): void
    {
        Storage::fake('public');
        $disk = Storage::disk('public');
        $disk->put('landing/a.jpg', $photo = UploadedFile::fake()->image('a.jpg', 1000, 500)->getContent());
        $page = LandingPage::firstOrCreate(['slug' => 'home']);
        $page->images = ['hero' => 'landing/a.jpg'];
        $page->save();
        $full = \Mockery::mock($disk)->makePartial();
        $full->shouldReceive('put')->once()->andReturnUsing(function (string $path) use ($disk): bool {
            $disk->put($path, 'a medias');

            return false;
        });
        Storage::set('public', $full);

        $this->assertSame($photo, $this->get('/web/imagenes/hero?w=900')->assertOk()->streamedContent());
        $this->assertSame(['landing/a.jpg'], $disk->files('landing'));
    }

    public function test_password_fields_for_other_people_are_not_autofilled(): void
    {
        $this->actingAs(User::factory()->admin()->create());
        foreach (['/admin/restaurantes/crear', '/admin/motorizados/crear'] as $url) {
            $this->get($url)->assertOk()->assertSee('autocomplete="new-password"', false);
        }
    }

    public function test_landing_shows_only_restaurants_that_can_be_opened(): void
    {
        foreach (['Visible' => [true, true], 'Apagado' => [false, true], 'Cerrado' => [true, false]] as $name => [$active, $open]) {
            DB::table('restaurants')->insert([
                'user_id' => User::factory()->restaurant()->create()->id, 'name' => $name, 'address' => 'Centro',
                'phone' => '70000000', 'latitude' => 14.1, 'longitude' => -89.1, 'is_active' => $active, 'is_open' => $open,
            ]);
        }
        $this->get('/')->assertOk()->assertSee('Restaurantes de la zona')->assertSee('Visible')
            ->assertDontSee('Apagado')->assertDontSee('Cerrado')->assertDontSee('70000000');
    }

    public function test_order_page_loads_the_newest_web_app_and_warns_when_there_is_none(): void
    {
        $public = storage_path('framework/testing/web-'.uniqid());
        app()->usePublicPath($public);
        $this->get('/pedir')->assertStatus(503)->assertSee('Volvemos en unos minutos');
        File::makeDirectory($public.'/web-app/subiendo', recursive: true);
        $this->get('/pedir')->assertStatus(503);
        File::makeDirectory($public.'/web-app/20261226-1000');
        File::makeDirectory($public.'/web-app/20261227-0900');
        $this->get('/pedir')->assertOk()->assertSee('/web-app/20261227-0900/flutter_bootstrap.js', false)
            ->assertDontSee('20261226-1000', false);
        File::deleteDirectory($public);
    }
}
