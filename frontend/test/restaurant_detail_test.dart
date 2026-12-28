import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/features/cliente/carrito/cart_provider.dart';
import 'package:torogo/features/cliente/carrito/cart_bar.dart';
import 'package:torogo/features/cliente/restaurante/restaurant_detail_screen.dart';
import 'package:torogo/models/restaurant.dart';

void main() {
  testWidgets('La carta filtra categorías sin agregar platos hasta confirmar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final restaurant = <String, dynamic>{
      'id': 1,
      'name': 'Restaurante de prueba',
      'address': 'Centro de Tejutla',
      'latitude': 14.1,
      'longitude': -89.1,
      'is_open': true,
      'is_busy': false,
      'estimated_delivery_minutes': 30,
      'delivery_fee': '2.00',
      'distance_km': 0.9,
    };
    int loads = 0;
    final client = MockClient((request) async {
      expect(request.url.path.endsWith('/restaurants/1'), isTrue);
      loads++;
      return http.Response(
        jsonEncode({
          'restaurant': restaurant,
          // El 99 ya no está en la carta: se salta.
          'top_product_ids': [99, 2],
          'categories': [
            for (final entry in [
              (1, 'Pizzas', 'Pizza personal'),
              (2, 'Bebidas', 'Limonada'),
            ])
              {
                'id': entry.$1,
                'name': entry.$2,
                'sort_order': entry.$1,
                'products': [
                  {
                    'id': entry.$1,
                    'name': entry.$3,
                    'price': '4.50',
                    'regular_price': entry.$1 == 1 ? '6.00' : '4.50',
                    'is_available': true,
                    'sort_order': 0,
                  },
                ],
              },
          ],
        }),
        200,
      );
    });
    addTearDown(client.close);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: RestaurantDetailScreen(
              restaurant: Restaurant.fromJson(restaurant),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CartBar), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName ==
                  'assets/home-pupusas.webp',
        ),
        findsOneWidget,
      );
      final info = find.text('A 0.9 km de vos · Ver información');
      await tester.ensureVisible(info);
      await tester.pumpAndSettle();
      await tester.tap(info);
      await tester.pumpAndSettle();
      expect(find.textContaining('Centro de Tejutla'), findsOneWidget);
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      final drinks = find.widgetWithText(ChoiceChip, 'Bebidas');
      final pageScroll = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(drinks, 200, scrollable: pageScroll);
      await tester.ensureVisible(drinks);
      await tester.pumpAndSettle();
      expect(drinks.hitTestable(), findsOneWidget);
      await tester.tap(drinks);
      await tester.pumpAndSettle();
      expect(find.text('Pizza personal'), findsNothing);
      expect(find.text('Limonada'), findsOneWidget);
      // La oferta solo sale en "Todo el menú"; el buscador filtra por nombre.
      expect(find.text('En oferta'), findsNothing);
      expect(find.text('Lo más pedido'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Todo el menú'));
      await tester.pumpAndSettle();
      expect(find.text('En oferta'), findsOneWidget);
      expect(find.byKey(const ValueKey('menu-photo-1')), findsOneWidget);
      expect(find.text('Lo más pedido'), findsOneWidget);
      expect(find.byKey(const ValueKey('menu-photo-2')), findsOneWidget);
      await tester.tap(find.byTooltip('Buscar en el menú'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'sushi');
      await tester.pumpAndSettle();
      expect(find.text('No encontramos ese plato'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'LIMO');
      await tester.pumpAndSettle();
      expect(find.text('Pizza personal'), findsNothing);
      expect(find.text('Limonada'), findsOneWidget);
      expect(loads, 1);
      final add = find.byTooltip('Ver Limonada y agregar');
      await tester.ensureVisible(add);
      expect(tester.getSize(add).width, greaterThanOrEqualTo(48));
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(container.read(cartProvider).isEmpty, isTrue);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton &&
                    widget.tooltip == 'Disminuir cantidad',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Aumentar cantidad'));
      await tester.pump();
      await tester.tap(find.byTooltip('Aumentar cantidad'));
      await tester.pump();
      await tester.tap(find.byTooltip('Disminuir cantidad'));
      await tester.pumpAndSettle();
      expect(find.text(r'Agregar al carrito · $9.00'), findsOneWidget);
      await tester.tap(find.text(r'Agregar al carrito · $9.00'));
      await tester.pumpAndSettle();
      expect(container.read(cartProvider).quantityOf(2), 2);
      expect(find.text('Ver pedido').hitTestable(), findsOneWidget);
      expect(tester.getSize(find.byType(CartBar)).height, lessThan(160));
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Una oferta que es lo más pedido sale una vez, con etiqueta', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final restaurant = <String, dynamic>{
      'id': 1,
      'name': 'Restaurante de prueba',
      'address': 'Centro de Tejutla',
      'latitude': 14.1,
      'longitude': -89.1,
      'is_open': true,
      'is_busy': false,
      'estimated_delivery_minutes': 30,
      'delivery_fee': '2.00',
      'distance_km': 0.9,
    };
    Map<String, dynamic> dish(int id, String name, String regular) => {
      'id': id,
      'name': name,
      'price': '4.50',
      'regular_price': regular,
      'is_available': true,
      'sort_order': id,
    };
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'restaurant': restaurant,
          'top_product_ids': [2, 1],
          'categories': [
            {
              'id': 1,
              'name': 'Platos',
              'sort_order': 1,
              'products': [
                dish(1, 'Pizza', '6.00'),
                dish(2, 'Limonada', '4.50'),
              ],
            },
          ],
        }),
        200,
      ),
    );
    addTearDown(client.close);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: RestaurantDetailScreen(
              restaurant: Restaurant.fromJson(restaurant),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Lo más pedido'), findsOneWidget);
      expect(find.text('En oferta'), findsNothing);
      expect(find.text('Oferta'), findsOneWidget);
      double left(int id) =>
          tester.getTopLeft(find.byKey(ValueKey('menu-photo-$id'))).dx;
      expect(left(2), lessThan(left(1)));
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
