import 'package:latlong2/latlong.dart';

import '../../../core/api_client.dart';
import '../../../models/delivery_zone.dart';
import '../../../models/restaurant.dart';
import '../../../models/food_category.dart';

/// Todo lo que necesita la pantalla del Home de una sola vez.
class HomeData {
  const HomeData({
    required this.zone,
    required this.restaurants,
    this.categories = const [],
    this.coverage = const [],
  });

  final List<FoodCategory> categories;

  /// null = el cliente esta fuera de toda zona de reparto.
  final DeliveryZone? zone;

  final List<Restaurant> restaurants;

  /// Los contornos de las zonas de reparto. Solo llegan estando afuera.
  final List<List<LatLng>> coverage;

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

    return HomeData(
      categories: (json['food_categories'] as List<dynamic>? ?? [])
          .map((value) => FoodCategory.fromJson(value as Map<String, dynamic>))
          .toList(),
      coverage: [
        for (final ring in json['coverage'] as List<dynamic>? ?? const [])
          [
            // GeoJSON pone primero la longitud.
            for (final point in ring as List<dynamic>)
              LatLng(
                ((point as List<dynamic>)[1] as num).toDouble(),
                (point[0] as num).toDouble(),
              ),
          ],
      ],
      zone: zoneJson == null
          ? null
          : DeliveryZone.fromJson(zoneJson as Map<String, dynamic>),
      restaurants: rawList
          .cast<Map<String, dynamic>>()
          .map(Restaurant.fromJson)
          .toList(),
    );
  }
}
