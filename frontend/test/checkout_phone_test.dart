import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/features/cliente/carrito/cart_provider.dart';
import 'package:torogo/features/cliente/pedido/checkout_screen.dart';
import 'package:torogo/features/cliente/pedido/order_sent_screen.dart';
import 'package:torogo/models/product.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('Sin teléfono lo pide en el checkout y después manda el pedido', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'torogo_token': 'token'});
    final container = ProviderContainer();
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
    final restaurant = {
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
    final address = {
      'id': 1,
      'label': 'Casa',
      'address': 'Mi casa',
      'latitude': 14.2,
      'longitude': -89.2,
      'is_default': true,
    };
    String? phone;
    var orders = 0;
    final slow = Completer<void>();
    var holdMe = false;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/me')) {
        if (request.method == 'PATCH') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['name'], 'Ana');
          phone = body['phone'] as String?;
        }
        if (holdMe) await slow.future;
        return _json({
          'id': 9,
          'name': 'Ana',
          'email': 'ana@example.com',
          'phone': phone,
          'role': 'client',
          'role_label': 'Cliente',
        });
      }
      if (path.endsWith('/addresses')) {
        return _json({
          'addresses': [address],
        });
      }
      if (path.endsWith('/restaurants/7')) {
        return _json({'restaurant': restaurant, 'categories': <dynamic>[]});
      }
      if (request.method == 'POST' && path.endsWith('/orders')) {
        orders++;
        if (phone == null) {
          return _json({
            'message': 'Agregá tu teléfono.',
            'errors': {
              'phone': ['Agregá tu teléfono.'],
            },
          }, 422);
        }
        return _json({
          'order': {
            'id': 42,
            'status': 'pending',
            'status_label': 'Pendiente',
            'is_active': true,
            'restaurant': restaurant,
            'delivery': address,
            'items': <dynamic>[],
            'subtotal': '4.00',
            'delivery_fee': '2.00',
            'courier_fee': '1.50',
            'platform_fee': '0.50',
            'total': '6.00',
            'tip_amount': '0.00',
            'payment_method': 'cash',
          },
        }, 201);
      }
      return http.Response('', 404);
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CheckoutScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final confirm = find.widgetWithText(FilledButton, 'Hacer pedido');
      holdMe = true;
      await tester.tap(confirm);
      await tester.pump(const Duration(seconds: 1));
      // Con mala señal, otro toque mientras carga no abre una segunda hoja.
      expect(orders, 1);
      await tester.tap(find.byType(FilledButton).last, warnIfMissed: false);
      await tester.pump(const Duration(seconds: 1));
      slow.complete();
      await tester.pumpAndSettle();
      expect(find.text('Agregá tu teléfono'), findsOneWidget);

      // Puede arrepentirse: sigue con su carrito y sin pedido.
      await tester.tap(find.text('Volver al pedido'));
      await tester.pumpAndSettle();
      expect(container.read(cartProvider).quantityOf(3), 1);
      expect(orders, 1);

      await tester.tap(confirm);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar y pedir'));
      await tester.pumpAndSettle();
      expect(
        find.text('Usá 8 dígitos que comiencen con 2, 6 o 7.'),
        findsOneWidget,
      );
      expect(phone, isNull);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Teléfono'),
        '7123 4567',
      );
      await tester.tap(find.text('Guardar y pedir'));
      await tester.pumpAndSettle();
      expect(phone, '7123 4567');
      expect(orders, 3);
      expect(find.byType(OrderSentScreen), findsOneWidget);
      expect(container.read(cartProvider).isEmpty, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => client);
  });
}
