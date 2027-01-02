<?php

namespace App\Http\Controllers;

use App\Models\LandingPage;
use App\Models\Restaurant;
use App\Models\RestaurantCategory;
use App\Support\WebPhoto;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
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
            'srcsets' => $page->imageSrcsets(),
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

    /** La foto del banner del Inicio. Es una sola: la dirección cambia con ?v=. */
    public function banner(): StreamedResponse
    {
        $path = LandingPage::banner()->images['photo'] ?? null;
        abort_unless($path && Storage::disk('public')->exists($path), 404);

        return Storage::disk('public')->response($path, null, [
            'X-Content-Type-Options' => 'nosniff',
            'Cache-Control' => 'private, max-age=31536000, immutable',
        ]);
    }

    public function image(Request $request, string $slot): StreamedResponse
    {
        abort_unless(array_key_exists($slot, config('landing.images')), 404);
        $path = LandingPage::current()->images[$slot] ?? null;
        $disk = Storage::disk('public');
        abort_unless($path && $disk->exists($path), 404);

        // Se achica la primera vez que alguien la pide; si no se puede, va la original.
        $width = $request->integer('w');
        $width = in_array($width, LandingPage::IMAGE_WIDTHS, true) ? $width : max(LandingPage::IMAGE_WIDTHS);
        $resized = LandingPage::resizedPath($path, $width);
        if (! $disk->exists($resized) && $webp = WebPhoto::shrink($disk->get($path), $width)) {
            // Se arma aparte y se mueve: así nadie recibe una foto a medio escribir.
            $draft = $resized.'.'.Str::random(8);
            // Con el disco lleno queda cortada: se borra y va la original.
            $disk->put($draft, $webp) ? $disk->move($draft, $resized) : $disk->delete($draft);
        }

        return $disk->response($disk->exists($resized) ? $resized : $path, null, [
            'X-Content-Type-Options' => 'nosniff',
            // Una foto nueva cambia de dirección (?v=). Privado, porque la respuesta lleva la cookie de sesión.
            'Cache-Control' => 'private, max-age=31536000, immutable',
        ]);
    }
}
