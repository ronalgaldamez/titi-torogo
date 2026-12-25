import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/features/motorizado/courier_screen.dart';

void main() {
  testWidgets(
    'Las acciones identifican cada pedido, permanecen visibles y conservan la confirmación',
    (tester) async {
      SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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
      int mutations = 0;
      String pickupStatus = 'ready';
      String? phone;
      Map<String, dynamic> order(int id, String status) => {
        'id': id,
        'status': status,
        'status_label': status == 'ready' ? 'Listo para recoger' : 'En camino',
        'is_active': true,
        'pickup_pin_required': id == 21 && status == 'ready',
        'delivery_pin_required': id == 21 && status == 'picked_up',
        'restaurant': {
          'id': 7,
          'name': 'Restaurante de prueba',
          'address': 'Centro',
          'latitude': 14.1,
          'longitude': -89.1,
        },
        'delivery': {
          'address':
              'Dirección larga para comprobar el desplazamiento del contenido del pedido',
          'reference': 'Portón azul',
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
        'customer_phone': phone,
      };
      final client = MockClient((request) async {
        if (request.url.host == 'tile.openstreetmap.org') {
          return http.Response.bytes(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
            ),
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        if (request.method != 'GET') mutations++;
        if (request.method == 'PATCH' &&
            request.url.path.endsWith('/courier/orders/21')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['status'] == 'delivered') {
            expect(body['delivery_pin'], '098765');
            expect(body.containsKey('pickup_pin'), isFalse);
            pickupStatus = 'delivered';
            return http.Response(
              jsonEncode({'order': order(21, pickupStatus)}),
              200,
            );
          }
          expect(body['status'], 'picked_up');
          if (body['pickup_pin'] != '012345') {
            return http.Response('{"message":"PIN incorrecto"}', 422);
          }
          pickupStatus = 'picked_up';
          return http.Response(
            jsonEncode({'order': order(21, pickupStatus)}),
            200,
          );
        }
        if (request.url.path.endsWith('/me')) {
          return http.Response('{"is_available":false}', 200);
        }
        if (request.url.path.endsWith('/courier/summary')) {
          return http.Response(
            '{"date":"2026-10-07","deliveries":0,"earnings":"0.00"}',
            200,
          );
        }
        if (request.url.path.endsWith('/courier/orders')) {
          return http.Response(
            jsonEncode({
              'orders': [
                if (pickupStatus != 'delivered') order(21, pickupStatus),
                order(22, 'picked_up'),
              ],
            }),
            200,
          );
        }
        fail('Petición inesperada: ${request.url}');
      });
      addTearDown(client.close);
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const CourierScreen(onLogout: null),
          ),
        );
        await tester.tap(find.byTooltip('Actualizar'));
        for (int i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        final pickup = find.byKey(const ValueKey('courier-action-21'));
        final delivery = find.byKey(const ValueKey('courier-action-22'));
        expect(pickup.hitTestable(), findsOneWidget);
        expect(delivery.hitTestable(), findsOneWidget);
        await tester.drag(find.byType(ListView).first, const Offset(0, -500));
        await tester.pump();
        expect(delivery.hitTestable(), findsOneWidget);
        await tester.tap(pickup);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Pedile el PIN al restaurante'), findsOneWidget);
        tester.view.viewInsets = const FakeViewPadding(bottom: 320);
        addTearDown(tester.view.resetViewInsets);
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.text('Confirmar recogida').hitTestable(), findsOneWidget);
        await tester.enterText(find.byType(TextField), '1a23');
        await tester.pump();
        await tester.tap(find.text('Confirmar recogida'));
        await tester.pump(const Duration(milliseconds: 300));
        // Con el PIN incompleto la hoja sigue abierta y no se manda nada.
        expect(find.text('Pedile el PIN al restaurante'), findsOneWidget);
        expect(find.text('Primero cobrá en efectivo'), findsNothing);
        expect(mutations, 0);
        await tester.ensureVisible(find.text('Todavía no'));
        await tester.pump();
        await tester.tap(find.text('Todavía no'));
        tester.view.resetViewInsets();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(pickup);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.enterText(find.byType(TextField), '111111');
        await tester.pump();
        await tester.tap(find.text('Confirmar recogida'));
        for (int i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(find.text('PIN incorrecto'), findsOneWidget);
        expect(mutations, 1);
        await tester.tap(pickup);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.enterText(find.byType(TextField), '012345');
        await tester.pump();
        await tester.tap(find.text('Confirmar recogida'));
        for (int i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(pickupStatus, 'picked_up');
        expect(mutations, 2);
        tester
            .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
            .clearSnackBars();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          tester.getBottomRight(delivery).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(NavigationBar)).dy),
        );
        await tester.ensureVisible(delivery);
        await tester.tap(delivery);
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.text('¿Marcar el pedido #22 como entregado?'),
          findsOneWidget,
        );
        expect(
          find.text(
            r'Se cobra $6.00 en efectivo al cliente. Después no se puede deshacer.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancelar'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(mutations, 2);
        await tester.ensureVisible(pickup);
        await tester.tap(pickup);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Pedile el PIN al cliente'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '098765');
        await tester.pump();
        expect(find.text('Primero cobrá en efectivo'), findsOneWidget);
        await tester.tap(
          find.widgetWithText(FilledButton, 'Confirmar entrega'),
        );
        for (int i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(pickupStatus, 'delivered');
        expect(mutations, 3);

        // Queda solo el #22: sin teléfono no hay botón; con teléfono, sí.
        tester
            .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
            .clearSnackBars();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Llamar al cliente'), findsNothing);
        expect(find.text('Este cliente no dejó teléfono.'), findsOneWidget);
        const launcher = MethodChannel('plugins.flutter.io/url_launcher');
        final opened = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          launcher,
          (call) async {
            opened.add((call.arguments as Map)['url'] as String);
            return true;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            launcher,
            null,
          ),
        );
        phone = '70123456';
        await tester.ensureVisible(find.byTooltip('Actualizar'));
        await tester.pump();
        await tester.tap(find.byTooltip('Actualizar'));
        for (int i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        await tester.ensureVisible(find.text('Llamar al cliente'));
        await tester.pump();
        await tester.tap(find.text('Llamar al cliente'));
        await tester.pump();
        expect(opened, ['tel:70123456']);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    },
  );
}
