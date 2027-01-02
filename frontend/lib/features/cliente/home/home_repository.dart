import '../../../core/api_client.dart';
import '../../../models/delivery_zone.dart';
import '../../../models/restaurant.dart';
import '../../../models/food_category.dart';
import '../../../models/product.dart';

/// Un plato en oferta y el local que lo vende.
typedef HomeOffer = ({Restaurant restaurant, Product product});

/// La foto con título que se pone desde el panel, y el local que abre.
typedef HomeBanner = ({Restaurant restaurant, String title, String imageUrl});

/// Todo lo que necesita la pantalla del Home de una sola vez.
class HomeData {
  const HomeData({
    required this.zone,
    required this.restaurants,
    this.categories = const [],
    this.offers = const [],
    this.banner,
  });

  final HomeBanner? banner;

  /// Las vigentes al cargar, de mayor a menor descuento.
  final List<HomeOffer> offers;

  final List<FoodCategory> categories;

  /// null = el cliente esta fuera de toda zona de reparto.
  final DeliveryZone? zone;

  final List<Restaurant> restaurants;

  bool get isOutsideCoverage => zone == null;
}

/// La capa de datos del Home.
///
/// La pantalla no sabe que existe HTTP: solo pide [load] y recibe objetos.
/// El dia que cambiemos de endpoint, o agreguemos cache, se toca solo aqui.
class HomeRepository {
  HomeRepository(this._api);

  final ApiClient _api;

  Future<HomeData> load({
    required double latitude,
    required double longitude,
  }) async {
    final Map<String, dynamic> json = await _api.get(
      '/restaurants',
      query: {'latitude': latitude, 'longitude': longitude},
    );

    final dynamic zoneJson = json['zone'];

    final List<dynamic> rawList =
        (json['restaurants'] as List<dynamic>?) ?? <dynamic>[];

    final restaurants = rawList
        .cast<Map<String, dynamic>>()
        .map(Restaurant.fromJson)
        .toList();
    final byId = {for (final r in restaurants) r.id: r};

    final banner = json['banner'] as Map<String, dynamic>?;
    final bannerPlace = byId[banner?['restaurant_id']];

    return HomeData(
      banner: banner == null || bannerPlace == null
          ? null
          : (
              restaurant: bannerPlace,
              title: banner['title'] as String,
              imageUrl: banner['image_url'] as String,
            ),
      offers: [
        for (final offer in json['offers'] as List<dynamic>? ?? [])
          if (byId[offer['restaurant_id']] case final restaurant?)
            (
              restaurant: restaurant,
              product: Product.fromJson(
                offer['product'] as Map<String, dynamic>,
              ),
            ),
      ],
      categories: (json['food_categories'] as List<dynamic>? ?? [])
          .map((value) => FoodCategory.fromJson(value as Map<String, dynamic>))
          .toList(),
      zone: zoneJson == null
          ? null
          : DeliveryZone.fromJson(zoneJson as Map<String, dynamic>),
      restaurants: restaurants,
    );
  }
}
