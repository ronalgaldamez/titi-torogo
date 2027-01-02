import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/order_sound.dart';
import 'package:torogo/features/restaurante/pedidos/orders_screen.dart';
import 'package:torogo/models/restaurant.dart';

import 'restaurant_history_test.dart' show historyOrder;

Restaurant restaurant(bool isOpen) => Restaurant.fromJson({
  'id': 1,
  'name': 'Local',
  'address': 'Centro',
  'latitude': 14.1,
  'longitude': -89.1,
  'is_open': isOpen,
  'is_busy': false,
  'estimated_delivery_minutes': 30,
});

void main() {
  testWidgets('Suena mientras haya un pedido sin responder', (tester) async {
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    final sound = OrderSound.instance;
    var status = 'accepted';
    var online = true;
    var expired = false;
    final client = MockClient((request) async {
      if (!online) throw http.ClientException('sin red');
      if (expired) return http.Response('{"message":"x"}', 401);
      if (request.method == 'PATCH') status = 'accepted';
      final order = {...historyOrder(1, status), 'status_label': ''};
      return http.Response(
        jsonEncode({
          'order': order,
          'orders': [order],
          // Sin id: no se abre el tiempo real.
          'restaurant': {'id': 0, 'name': 'Local'},
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: OrdersScreen()));
      await tester.pumpAndSettle();
      expect(sound.ringing, isFalse);

      Future<void> nextCheck() async {
        await tester.pump(const Duration(seconds: 15));
        await tester.pumpAndSettle();
      }

      status = 'pending';
      await nextCheck();
      expect(sound.ringing, isTrue);

      online = false;
      await nextCheck();
      expect(sound.ringing, isFalse, reason: 'sin conexión se calla');
      online = true;
      await nextCheck();
      expect(sound.ringing, isTrue);

      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      expect(sound.ringing, isFalse, reason: 'ya lo aceptó');

      status = 'pending';
      await nextCheck();
      expect(sound.ringing, isTrue);
      sound.blocked.value = true;
      await tester.pumpAndSettle();
      expect(find.textContaining('Sin sonido'), findsOneWidget);
      sound.blocked.value = false;

      await tester.pumpWidget(const SizedBox.shrink());
      expect(sound.ringing, isFalse, reason: 'al salir se calla');

      expired = true;
      for (final isOpen in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(home: OrdersScreen(restaurant: restaurant(isOpen))),
        );
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
        expect(
          sound.untilTouch,
          isOpen,
          reason: 'sesión vencida: avisa solo si el local está abierto',
        );
      }
      sound.untilTouch = false;
      sound.ring(false);
    }, () => client);
  });
}
