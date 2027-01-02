<?php

namespace App\Http\Controllers\Api;

use App\Enums\OrderStatus;
use App\Http\Controllers\Controller;
use App\Http\Requests\RestaurantDetailRequest;
use App\Http\Requests\RestaurantIndexRequest;
use App\Http\Resources\DeliveryZoneResource;
use App\Http\Resources\MenuCategoryResource;
use App\Http\Resources\ProductResource;
use App\Http\Resources\RestaurantResource;
use App\Models\DeliveryZone;
use App\Models\LandingPage;
use App\Models\MenuCategory;
use App\Models\OrderItem;
use App\Models\Product;
use App\Models\Restaurant;
use App\Models\RestaurantCategory;
use App\Http\Resources\RestaurantCategoryResource;
use App\Support\Geometry;
use App\Support\OrderArrival;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Collection;

/**
 * El Home del cliente.
 *
 * No pregunta "¿que restaurantes estan cerca?" sino "¿que restaurantes
 * puedo entregar donde estas?". La diferencia importa: en Tejutla puede
 * haber un restaurante a 2 km en linea recta al que no se puede llegar
 * porque esta al otro lado del cerro.
 */
class RestaurantController extends Controller
{
    /**
     * GET /api/restaurants?latitude=..&longitude=..
     *
     * Devuelve la zona del cliente y los restaurantes de ahi (tambien los cerrados),
     * ordenados del mas cercano al mas lejano.
     */
    public function index(RestaurantIndexRequest $request): JsonResponse
    {
        $latitude = (float) $request->validated('latitude');
        $longitude = (float) $request->validated('longitude');

        $zone = $this->findZone($latitude, $longitude);

        // Fuera de toda zona. No inventamos un error tecnico: la app recibe
        // una respuesta valida y puede mostrar "todavia no llegamos aqui",
        // que es informacion util en vez de un 500.
        if ($zone === null) {
            return response()->json([
                'zone' => null,
                'restaurants' => [],
            ]);
        }

        $restaurants = Restaurant::query()
            ->with('categories')
            ->where('is_active', true)
            // Los cerrados tambien van: la app los muestra aparte, abajo. Pero sin
            // ningun plato (uno recien registrado) no hay nada que ver ni pedir.
            ->whereHas('menuCategories.products', fn ($products) => $products->where('is_available', true))
            ->get();

        foreach ($restaurants as $restaurant) {
            // Distancia al cliente, para mostrarla y para ordenar.
            $restaurant->setAttribute('distance_km', Geometry::distanceKm(
                $latitude,
                $longitude,
                $restaurant->latitude,
                $restaurant->longitude,
            ));

            // null = hereda la tarifa de la zona (el caso normal).
            // Un valor propio es una promocion del restaurante, como
            // "envio gratis" absorbiendo el costo.
            $restaurant->setAttribute(
                'resolved_delivery_fee',
                $restaurant->delivery_fee ?? $zone->deliveryFee(),
            );
        }

        // Los mas cercanos primero: es el orden que el cliente espera.
        $restaurants = $restaurants->sortBy('distance_km')->values();

        return response()->json([
            'zone' => new DeliveryZoneResource($zone),
            'restaurants' => RestaurantResource::collection($restaurants),
            'banner' => $this->banner($restaurants->where('is_open', true)),
            'offers' => $this->offers($restaurants->where('is_open', true)),
            'food_categories' => RestaurantCategoryResource::collection(
                RestaurantCategory::where('is_active', true)->orderBy('sort_order')->orderBy('id')->get(),
            ),
        ]);
    }

    /**
     * GET /api/restaurants/{restaurant}?latitude=..&longitude=..
     *
     * El detalle: el restaurante con su menu, agrupado por categorias.
     *
     * Es la pantalla a la que se llega desde el Home — y es PUBLICA, igual
     * que el listado: el cliente mira la carta antes de crear su cuenta.
     */
    public function show(
        RestaurantDetailRequest $request,
        int $restaurant,
    ): JsonResponse {
        $model = Restaurant::query()
            ->with('categories')
            ->where('is_active', true)
            ->findOrFail($restaurant);

        // AL REVES QUE EL MENU DEL RESTAURANTE: aca van solo los platos
        // DISPONIBLES.
        //
        // El dueno necesita ver los agotados para poder reactivarlos; el
        // cliente no tiene por que ver lo que hoy no hay. La misma tabla, dos
        // preguntas distintas.
        $categories = $model->menuCategories()
            ->with([
                'products' => fn ($query) => $query->where('is_available', true),
            ])
            ->get()
            // Y una categoria que se quedo SIN ningun plato disponible no se
            // muestra: una seccion vacia en la carta es ruido.
            ->filter(fn (MenuCategory $category): bool => $category->products->isNotEmpty())
            ->values();

        // La ubicacion es OPCIONAL. Si la app la mando, se resuelven la
        // distancia y la tarifa igual que en el Home; si no, las dos viajan
        // en null y la app las completa despues.
        $latitude = $request->validated('latitude');
        $longitude = $request->validated('longitude');

        if ($latitude !== null && $longitude !== null) {
            $latitude = (float) $latitude;
            $longitude = (float) $longitude;

            $model->setAttribute('distance_km', Geometry::distanceKm(
                $latitude,
                $longitude,
                $model->latitude,
                $model->longitude,
            ));

            $zone = $this->findZone($latitude, $longitude);

            // Si no hay zona, queda null: la app ya sabe mostrar "todavia no
            // llegamos ahi" y no tiene sentido inventar una tarifa.
            $model->setAttribute(
                'resolved_delivery_fee',
                $model->delivery_fee ?? $zone?->deliveryFee(),
            );
            if ($zone !== null) {
                $model->setAttribute('arrival_minutes', OrderArrival::minutes($model, $model->distance_km));
            }
        }

        return response()->json([
            'restaurant' => new RestaurantResource($model),
            'categories' => MenuCategoryResource::collection($categories),
            'top_product_ids' => $this->topProductIds($model, $categories),
        ]);
    }

    /**
     * El banner del Inicio, solo si su restaurante está en la lista y abierto.
     *
     * @param  Collection<int, Restaurant>  $restaurants
     * @return array{restaurant_id: int, title: string, image_url: string}|null
     */
    private function banner(Collection $restaurants): ?array
    {
        $banner = LandingPage::banner();
        $content = $banner->content;
        if (! ($content['is_active'] ?? false) || ! $restaurants->contains('id', $content['restaurant_id'])) {
            return null;
        }

        return [
            'restaurant_id' => $content['restaurant_id'],
            'title' => $content['title'],
            'image_url' => route('banner.image', ['v' => sha1($banner->images['photo'])]),
        ];
    }

    /**
     * Las ofertas vigentes de los locales abiertos, de mayor a menor descuento.
     *
     * @param  Collection<int, Restaurant>  $restaurants
     * @return Collection<int, array{restaurant_id: int, product: ProductResource}>
     */
    private function offers(Collection $restaurants): Collection
    {
        return Product::query()
            ->whereIn('restaurant_id', $restaurants->pluck('id'))
            // Sin categoría no sale en la carta: tocarla no llevaría a ningún lado.
            ->whereHas('category')
            ->where('is_available', true)
            ->where('offer_enabled', true)
            // Con su zona horaria: PHP y PostgreSQL pueden usar distintas.
            ->where('offer_ends_at', '>', (new Product)->fromDateTime(now()))
            ->orderBy('id')
            ->get()
            // Si está vigente lo decide el mismo código que cobra.
            ->filter(fn (Product $product): bool => $product->effectivePrice() !== $product->price)
            ->sortByDesc(fn (Product $product): float => 1 - $product->sale_price / $product->price)
            ->take(50)
            ->map(fn (Product $product): array => [
                'restaurant_id' => $product->restaurant_id,
                'product' => new ProductResource($product),
            ])
            ->values();
    }

    /**
     * Los platos disponibles que salen en más pedidos entregados, del más al menos.
     *
     * Se cuentan pedidos y no unidades: diez pupusas en un pedido valen uno.
     * Viaja solo el orden; cuánto vende un local no es asunto del público.
     *
     * @param  Collection<int, MenuCategory>  $categories
     * @return Collection<int, int>
     */
    private function topProductIds(Restaurant $restaurant, Collection $categories): Collection
    {
        $available = $categories->flatMap->products->pluck('id');

        return OrderItem::query()
            ->join('orders', 'orders.id', '=', 'order_items.order_id')
            ->where('orders.restaurant_id', $restaurant->id)
            ->where('orders.status', OrderStatus::Delivered)
            ->where('orders.delivered_at', '>=', now()->subDays(90))
            ->whereNull('orders.deleted_at')
            ->whereIn('order_items.product_id', $available)
            ->groupBy('order_items.product_id')
            // Tres clientes distintos: el gusto de uno solo no es lo más pedido.
            ->havingRaw('count(distinct orders.user_id) >= 3')
            ->orderByRaw('count(distinct orders.id) desc, order_items.product_id')
            // Media carta como mucho: en una de tres platos se repetirían todos.
            ->limit(min(6, intdiv($available->count(), 2)))
            ->pluck('order_items.product_id');
    }

    /**
     * La primera zona ACTIVA que cubre el punto.
     *
     * Se recorren en PHP porque hoy hay una sola zona. Con muchas, esto se
     * resuelve con un indice geografico (PostGIS) en vez de recorrerlas.
     */
    private function findZone(float $latitude, float $longitude): ?DeliveryZone
    {
        return DeliveryZone::query()
            ->where('is_active', true)
            ->get()
            ->first(fn (DeliveryZone $zone) => $zone->contains($latitude, $longitude));
    }
}
