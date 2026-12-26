<?php

namespace App\Http\Controllers;

use App\Models\LandingPage;
use App\Models\Restaurant;
use App\Models\RestaurantCategory;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Storage;
use Illuminate\View\View;
use Symfony\Component\HttpFoundation\StreamedResponse;

class LandingController extends Controller
{
    public function index(): View
    {
        $page = LandingPage::current();

        return view('landing.index', [
            'content' => $page->texts(),
            'images' => $page->imageUrls(),
            'categories' => RestaurantCategory::where('is_active', true)
                ->orderBy('sort_order')->orderBy('id')->limit(5)->get(),
            // Solo abiertos: la lista de /pedir no trae los cerrados.
            'restaurants' => Restaurant::query()->with('categories')->where('is_active', true)->where('is_open', true)
                ->orderByRaw('cover_path is null')->orderBy('id')->limit(3)->get()
                ->map(fn (Restaurant $restaurant): array => [
                    'name' => $restaurant->name,
                    'categories' => $restaurant->categories->pluck('name')->join(', '),
                    'time' => $restaurant->preparationMaximumMinutes().' min',
                    'cover' => $restaurant->cover_path
                        ? Storage::disk('s3')->temporaryUrl($restaurant->cover_path, now()->addHour())
                        : null,
                ]),
        ]);
    }

    public function order(): Response
    {
        // Cada versión de la app web se sube a su propia carpeta: la última es la vigente
        // y quien ya la tenía abierta sigue con la suya.
        // Solo nombres con fecha: una copia a medias lleva otro nombre.
        $versions = File::isDirectory(public_path('web-app'))
            ? preg_grep('/^\d{8}-\d{4}$/', array_map('basename', File::directories(public_path('web-app'))))
            : [];
        if ($versions === []) {
            return response()->view('landing.preparing', ['content' => LandingPage::current()->texts()], 503);
        }

        return response()->view('landing.order', ['app' => '/web-app/'.max($versions)]);
    }

    public function legal(string $document): View
    {
        $policy = config('legal.pages.'.$document);
        abort_unless(is_array($policy), 404);
        $content = LandingPage::current()->texts();
        $content['meta_title'] = $policy['title'].' · ToroGo';
        $content['meta_description'] = $policy['description'];

        return view('landing.legal', compact('policy', 'content', 'document'));
    }

    public function image(string $slot): StreamedResponse
    {
        abort_unless(array_key_exists($slot, config('landing.images')), 404);
        $path = LandingPage::current()->images[$slot] ?? null;
        abort_unless($path && Storage::disk('public')->exists($path), 404);
        $response = Storage::disk('public')->response($path, null, ['X-Content-Type-Options' => 'nosniff']);

        return $response;
    }
}
