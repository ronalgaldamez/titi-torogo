import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/api_client.dart';
import 'package:torogo/features/auth/login_screen.dart';
import 'package:torogo/features/cliente/carrito/cart_provider.dart';
import 'package:torogo/main.dart';

void main() {
  tearDown(() => ApiClient.onUnauthorized = null);

  testWidgets('Sin cuenta se puede entrar desde el carrito y desde Perfil', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const restaurant = {
      'id': 7,
      'name': 'Local',
      'address': 'Centro',
      'latitude': 14.1,
      'longitude': -89.1,
      'is_open': true,
      'is_busy': false,
      'estimated_delivery_minutes': 30,
      'delivery_fee': '2.00',
    };
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/restaurants/7')) {
        return http.Response(
          jsonEncode({
            'restaurant': restaurant,
            'categories': [
              {
                'id': 1,
                'name': 'Platos',
                'sort_order': 0,
                'products': [
                  {
                    'id': 3,
                    'name': 'Pupusa',
                    'price': '1.00',
                    'is_available': true,
                    'sort_order': 0,
                  },
                ],
              },
            ],
          }),
          200,
        );
      }
      // Sin cuenta no se pide nada que necesite sesión.
      expect(request.url.path, endsWith('/restaurants'));
      return http.Response(
        jsonEncode({
          'zone': {
            'id': 1,
            'name': 'Zona',
            'delivery_fee': '2.00',
            'courier_fee': '1.50',
            'platform_fee': '0.50',
          },
          'food_categories': [],
          'restaurants': [restaurant],
          'offers': [
            {
              'restaurant_id': 7,
              'product': {
                'id': 3,
                'name': 'Pupusa en oferta',
                'price': '1.00',
                'regular_price': '2.00',
                'offer_ends_at': '2099-01-01T00:00:00Z',
                'is_available': true,
                'sort_order': 0,
              },
            },
          ],
        }),
        200,
      );
    });
    addTearDown(client.close);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    Future<void> tapText(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await http.runWithClient(() async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const ToroGoApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tapText('Ver restaurantes sin cuenta');
      await tapText('Local');
      await tapText('Pupusa');
      await tester.tap(find.textContaining('Agregar al carrito'));
      await tester.pumpAndSettle();
      await tapText('Ver pedido');
      expect(find.text('Entrega'), findsNothing);
      await tapText('Entrar para pedir');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(container.read(cartProvider).quantityOf(3), 1);

      // Desde «Ofertas de hoy»: por la carta y por la barra del carrito.
      for (final fromMenu in [true, false]) {
        await tapText('Ver restaurantes sin cuenta');
        await tapText('Ver todas');
        if (fromMenu) await tapText('Pupusa en oferta');
        await tapText('Ver pedido');
        await tapText('Entrar para pedir');
        expect(find.byType(LoginScreen), findsOneWidget);
      }

      await tapText('Ver restaurantes sin cuenta');
      await tapText('Pedidos');
      await tapText('Entrar o crear cuenta');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
