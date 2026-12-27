import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/location.dart';
import 'package:torogo/features/cliente/carrito/cart_provider.dart';
import 'package:torogo/features/cliente/home/home_screen.dart';
import 'package:torogo/features/cliente/pedido/checkout_screen.dart';
import 'package:torogo/models/product.dart';

import 'map_tile.dart';

void main() {
  // La casa está en 14.2; 0.01 grados son 1.1 km.
  for (final (name, latitude, accuracy, slow, asks) in [
    ('lejos', 14.21, 10.0, false, true),
    ('lejos, con el GPS lento', 14.21, 10.0, true, true),
    ('en su casa', 14.2001, 10.0, false, false),
    ('con un GPS que no sabe bien', 14.21, 5000.0, false, false),
  ]) {
    testWidgets('Al pedir $name ${asks ? 'pregunta' : 'no pregunta'}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'torogo_token': 'token'});
      const gps = MethodChannel('flutter.baseflow.com/geolocator');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        gps,
        (call) async => switch (call.method) {
          'isLocationServiceEnabled' => true,
          'checkPermission' => 3,
          _ when slow => await Completer<Object>().future,
          _ => {
            'latitude': latitude,
            'longitude': -89.2,
            'timestamp': 0,
            'accuracy': accuracy,
          },
        },
      );
      addTearDown(() => messenger.setMockMethodCallHandler(gps, null));
      final container = ProviderContainer();
      // El Inicio ya sabía dónde estaba.
      if (slow) {
        container.read(homeVisitProvider).gps = Place(
          latitude: latitude,
          longitude: -89.2,
          isReal: true,
        );
      }
      addTearDown(container.dispose);
      await tester.runAsync(
        () => container
            .read(cartProvider.notifier)
            .add(
              const Product(
                id: 3,
                name: 'Sub',
                price: '4.00',
                isAvailable: true,
                sortOrder: 0,
              ),
              restaurantId: 7,
              restaurantName: 'Local',
            ),
      );
      var orders = 0;
      final client = MockClient((request) async {
        final path = request.url.path;
        if (request.url.host == 'tile.openstreetmap.org') return mapTile();
        if (path.endsWith('/me')) return http.Response('{"id": 9}', 200);
        if (path.endsWith('/addresses')) {
          return http.Response(
            jsonEncode({
              'addresses': [
                {
                  'id': 1,
                  'label': 'Casa',
                  'address': 'Mi casa',
                  'latitude': 14.2,
                  'longitude': -89.2,
                  'is_default': true,
                },
              ],
            }),
            200,
          );
        }
        if (path.endsWith('/restaurants/7')) {
          return http.Response(
            jsonEncode({
              'restaurant': {
                'id': 7,
                'name': 'Local',
                'address': 'Centro',
                'latitude': 14.1,
                'longitude': -89.1,
                'is_open': true,
                'is_busy': false,
                'estimated_delivery_minutes': 30,
                'delivery_fee': '2.00',
              },
              'categories': <dynamic>[],
            }),
            200,
          );
        }
        if (request.method == 'POST' && path.endsWith('/orders')) orders++;
        return http.Response(
          '{"message": "No hay motoristas", "errors": {"courier": ["x"]}}',
          422,
        );
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: CheckoutScreen()),
          ),
        );
        await tester.pumpAndSettle();
        final order = find.widgetWithText(FilledButton, 'Hacer pedido');
        await tester.tap(order);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        final question = find.text('¿Te lo llevamos ahí?');
        if (!asks) {
          expect(question, findsNothing);
          expect(orders, 1);
          return;
        }

        expect(orders, 0);
        expect(find.text('Estás a 1.1 km de «Casa»: Mi casa.'), findsOneWidget);
        await tester.tap(find.text('Cambiar dirección'));
        await tester.pumpAndSettle();
        expect(orders, 0);
        expect(find.text('Mi casa'), findsWidgets);
        Navigator.of(tester.element(find.text('Mi casa').last)).pop();
        await tester.pumpAndSettle();

        await tester.tap(order);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sí, ahí'));
        await tester.pumpAndSettle();
        expect(orders, 1);

        // Ya lo confirmó: al reintentar no se le pregunta otra vez.
        await tester.tap(order);
        await tester.pumpAndSettle();
        expect(question, findsNothing);
        expect(orders, 2);
        expect(tester.takeException(), isNull);
        // Que venzan los intentos del GPS lento.
        await tester.pump(const Duration(seconds: 20));
        await tester.pump(const Duration(seconds: 20));
      }, () => client);
    });
  }
}
