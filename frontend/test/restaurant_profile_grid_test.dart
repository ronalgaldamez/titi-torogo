import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/features/cliente/restaurante/restaurant_profile_widgets.dart';
import 'package:torogo/models/product.dart';
import 'package:torogo/models/restaurant.dart';

void main() {
  testWidgets(
    'Encabezado conserva los datos y abre información con texto grande',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var opened = false;
      const restaurant = Restaurant(
        id: 1,
        name: 'Los Tres Cerditos',
        address: 'Mall del Sol, km 51 carretera Troncal del Norte, Tejutla',
        latitude: 14.1,
        longitude: -89.1,
        isOpen: true,
        isBusy: false,
        estimatedDeliveryMinutes: 30,
        deliveryFee: '2.00',
        distanceKm: 0.1,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
              child: SingleChildScrollView(
                child: RestaurantProfileHeader(
                  restaurant: restaurant,
                  onInfo: () => opened = true,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Abierto'), findsOneWidget);
      expect(find.text('Preparación 30 min'), findsOneWidget);
      expect(find.text(r'Envío $2.00'), findsOneWidget);
      await tester.tap(find.text('A 0.1 km de vos · Ver información'));
      expect(opened, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Menú en filas admite nombres largos y texto grande', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final products = [
      for (var id = 1; id <= 3; id++)
        Product(
          id: id,
          name: 'Pupusa de frijol con queso y loroco $id',
          description: 'Preparada con ingredientes del restaurante.',
          price: '1.25',
          isAvailable: true,
          sortOrder: id,
        ),
    ];
    Product? opened;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: RestaurantProductList(
                  products: products,
                  onOpen: (value) => opened = value,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final first = find.byKey(const ValueKey('menu-product-1'));
    final second = find.byKey(const ValueKey('menu-product-2'));
    expect(
      tester.getBottomLeft(first).dy,
      lessThanOrEqualTo(tester.getTopLeft(second).dy),
    );
    await tester.ensureVisible(second);
    await tester.tap(second);
    expect(opened?.id, 2);
    await tester.ensureVisible(find.byKey(const ValueKey('menu-product-3')));
    expect(tester.takeException(), isNull);
  });
}
