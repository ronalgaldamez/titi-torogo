<?php

namespace Tests\Feature;

use App\Models\LandingPage;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class HomeBannerTest extends TestCase
{
    use RefreshDatabase;

    private function restaurant(): Restaurant
    {
        DB::table('delivery_zones')->insert([
            'name' => 'Zona', 'polygon' => json_encode(['type' => 'Polygon',
                'coordinates' => [[[-90, 14], [-89, 14], [-89, 15], [-90, 15], [-90, 14]]]]),
            'courier_fee' => '1.50', 'platform_fee' => '0.50', 'is_active' => true,
        ]);
        $id = DB::table('restaurants')->insertGetId([
            'user_id' => User::factory()->restaurant()->create()->id, 'name' => 'Pupusería', 'address' => 'Centro',
            'phone' => '70000000', 'latitude' => 14.1, 'longitude' => -89.1, 'is_open' => true, 'is_active' => true,
        ]);
        $category = DB::table('menu_categories')->insertGetId(['restaurant_id' => $id, 'name' => 'Pupusas']);
        DB::table('products')->insert(['restaurant_id' => $id, 'menu_category_id' => $category,
            'name' => 'Pupusa', 'price' => '0.50', 'is_available' => true]);

        return Restaurant::findOrFail($id);
    }

    private function photo(): UploadedFile
    {
        return UploadedFile::fake()->image('banner.jpg', 1600, 800);
    }

    public function test_admin_publishes_changes_and_turns_off_the_banner(): void
    {
        Storage::fake('public');
        $home = '/api/restaurants?latitude=14.2&longitude=-89.2';
        $restaurant = $this->restaurant();
        $this->getJson($home)->assertOk()->assertJsonPath('banner', null);
        $this->get(route('banner.image'))->assertNotFound();

        $this->actingAs(User::factory()->admin()->create());
        $form = ['title' => 'Hoy pupusas a 2x1', 'restaurant_id' => $restaurant->id, 'is_active' => '1'];
        $save = route('admin.settings.banner');
        $this->put($save, $form)->assertSessionHasErrors('photo');
        $this->put($save, [...$form, 'photo' => $this->photo()])->assertSessionHasNoErrors();
        $this->get(route('admin.settings.index'))->assertOk()->assertSee('Hoy pupusas a 2x1');

        $banner = $this->getJson($home)->assertOk()->assertJsonPath('banner.title', 'Hoy pupusas a 2x1')
            ->assertJsonPath('banner.restaurant_id', $restaurant->id)->json('banner');
        $this->assertSame(1200, getimagesizefromstring($this->get($banner['image_url'])->assertOk()->streamedContent())[0]);

        // Sin foto nueva conserva la que había; con una nueva borra la anterior.
        $first = LandingPage::banner()->images['photo'];
        $this->put($save, [...$form, 'title' => 'Otro'])->assertSessionHasNoErrors();
        $this->assertSame($first, LandingPage::banner()->images['photo']);
        $this->put($save, [...$form, 'photo' => $this->photo()])->assertSessionHasNoErrors();
        $this->assertCount(1, Storage::disk('public')->allFiles());
        $this->assertNotSame($banner['image_url'], $this->getJson($home)->json('banner.image_url'));

        // Cerrado no lleva a pedir nada.
        $restaurant->forceFill(['is_open' => false])->save();
        $this->getJson($home)->assertOk()->assertJsonPath('banner', null);
        $restaurant->forceFill(['is_open' => true])->save();
        $this->put($save, [...$form, 'is_active' => '0'])->assertSessionHasNoErrors();
        $this->getJson($home)->assertOk()->assertJsonPath('banner', null);
        $this->get('/')->assertOk();
    }

    public function test_only_the_admin_can_change_it_and_bad_data_is_rejected(): void
    {
        Storage::fake('public');
        $restaurant = $this->restaurant();
        $form = ['title' => 'Hoy', 'restaurant_id' => $restaurant->id, 'is_active' => '1', 'photo' => $this->photo()];
        $save = route('admin.settings.banner');
        $this->put($save, $form)->assertRedirect(route('login'));
        $this->actingAs($restaurant->user)->put($save, $form)->assertForbidden();

        $this->actingAs(User::factory()->admin()->create());
        foreach (['title' => str_repeat('x', 61), 'restaurant_id' => 999,
            'photo' => UploadedFile::fake()->create('nota.pdf', 10, 'application/pdf')] as $field => $bad) {
            $this->put($save, [...$form, $field => $bad])->assertSessionHasErrors($field);
        }
        // El formulario queda abajo: el error también sale arriba.
        $this->from(route('admin.settings.index'))->followingRedirects()
            ->put($save, [...$form, 'photo' => $this->photo()->size(4000)])
            ->assertSee('No se guardó. Usá una foto JPG, PNG o WebP de hasta 3 MB.');
        $this->assertSame([], Storage::disk('public')->allFiles());
        $this->assertDatabaseCount('landing_pages', 0);
    }
}
