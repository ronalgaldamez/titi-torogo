import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/features/motorizado/courier_screen.dart';

import 'map_tile.dart';

void main() {
  testWidgets('Una respuesta vieja no restaura un pedido ya reasignado', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'torogo_token': 'test-token',
    });
    // Mantiene pendiente el GPS inicial: la prueba usa el botón Actualizar,
    // sin depender de ubicación, mapas ni conexiones reales de Reverb.
    final gps = Completer<bool>();
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) => gps.future,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );

    final oldResponse = Completer<http.Response>();
    int loads = 0;
    bool failSummary = false;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/courier/history')) {
        return http.Response(
          '{"orders":[],"next_page":null,"summary":{"deliveries":2,"earnings":"3.30"},"from":"2026-10-07","to":"2026-10-07"}',
          200,
        );
      }
      if (request.url.path.endsWith('/courier/summary')) {
        if (failSummary) {
          return http.Response('{"message":"Sin conexión"}', 503);
        }
        return http.Response(
          '{"date":"2026-10-07","deliveries":2,"earnings":"3.30"}',
          200,
        );
      }
      if (request.url.path.endsWith('/me')) {
        return http.Response(
          '{"id":1,"name":"Motorizado Demo","email":"moto@torogo.local","role":"courier","role_label":"Motorizado","is_available":false}',
          200,
        );
      }
      if (request.url.path.endsWith('/courier/orders')) {
        loads++;
        return loads == 1
            ? oldResponse.future
            : http.Response('{"orders":[]}', 200);
      }
      fail('Petición inesperada: ${request.url}');
    });
    addTearDown(client.close);

    Future<void> flush() async {
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
    }

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: CourierScreen(onLogout: null)),
      );
      await tester.tap(find.byTooltip('Actualizar'));
      await flush();
      expect(loads, 1);
      await tester.tap(find.byTooltip('Actualizar'));
      await flush();
      expect(loads, 2);
      expect(find.text('2 entregas'), findsOneWidget);
      expect(find.text(r'$3.30'), findsOneWidget);
      expect(find.text('Cómo llegar'), findsNothing);

      oldResponse.complete(
        http.Response(
          jsonEncode(<String, dynamic>{
            'orders': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 16,
                'status': 'picked_up',
                'status_label': 'En camino',
                'is_active': true,
                'restaurant': <String, dynamic>{
                  'id': 7,
                  'name': 'Restaurante',
                  'address': 'Centro',
                  'latitude': 14.1,
                  'longitude': -89.1,
                },
                'delivery': <String, dynamic>{
                  'address': 'Casa',
                  'latitude': 14.2,
                  'longitude': -89.2,
                },
                'items': <dynamic>[],
                'subtotal': '4.00',
                'delivery_fee': '2.00',
                'courier_fee': '1.50',
                'platform_fee': '0.50',
                'total': '6.00',
                'payment_method': 'cash',
              },
            ],
          }),
          200,
        ),
      );
      await flush();
      expect(find.textContaining('#16'), findsNothing);
      expect(find.text('Cómo llegar'), findsNothing);
      expect(find.text('Confirmar entrega'), findsNothing);
      failSummary = true;
      await tester.tap(find.byTooltip('Actualizar'));
      await flush();
      expect(
        find.text(
          'No pudimos actualizar el resumen. Tocá Actualizar para reintentar.',
        ),
        findsOneWidget,
      );
      expect(find.text('Pedidos cerca'), findsOneWidget);
      expect(find.text(r'$3.30'), findsNothing);
      await tester.tap(find.text('Perfil'));
      await flush();
      expect(find.text('Motorizado Demo'), findsOneWidget);
      await tester.tap(find.text('Historial'));
      await flush();
      expect(find.text('Tus entregas'), findsOneWidget);
      await tester.tap(find.text('Inicio'));
      await flush();
      final link = find.text('Ver historial');
      await tester.ensureVisible(link);
      await tester.tap(link);
      await flush();
      expect(find.text('Tus entregas'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Sin señal el motorista conserva la dirección de su entrega', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    final gps = Completer<bool>();
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) => gps.future);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var down = false;
    final client = MockClient((request) async {
      if (request.url.host == 'tile.openstreetmap.org') return mapTile();
      if (down) return http.Response('{"message":"Sin servicio"}', 503);
      if (request.url.path.endsWith('/me')) {
        return http.Response('{"is_available":false}', 200);
      }
      if (request.url.path.endsWith('/courier/summary')) {
        return http.Response('{"deliveries":0,"earnings":"0.00"}', 200);
      }
      return http.Response(
        jsonEncode({
          'orders': [
            {
              'id': 16,
              'status': 'picked_up',
              'status_label': 'En camino',
              'is_active': true,
              'restaurant': {
                'id': 7,
                'name': 'Restaurante',
                'address': 'Centro',
                'latitude': 14.1,
                'longitude': -89.1,
              },
              'delivery': {
                'address': 'Casa azul',
                'latitude': 14.2,
                'longitude': -89.2,
              },
              'items': [],
              'subtotal': '4.00',
              'delivery_fee': '2.00',
              'courier_fee': '1.50',
              'platform_fee': '0.50',
              'total': '6.00',
              'payment_method': 'cash',
            },
          ],
        }),
        200,
      );
    });
    addTearDown(client.close);
    Future<void> refresh() async {
      await tester.tap(find.byTooltip('Actualizar'));
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
    }

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: CourierScreen(onLogout: null)),
      );
      await refresh();
      expect(find.text('Casa azul'), findsOneWidget);
      down = true;
      await refresh();
      expect(find.text('Casa azul'), findsOneWidget);
      expect(find.text('Sin servicio'), findsOneWidget);
      expect(find.text('No pudimos cargar tus pedidos'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
