import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/app_icons.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/core/widgets/torogo_map.dart';
import 'package:torogo/features/cliente/pedido/order_tracking_screen.dart';
import 'package:torogo/features/cliente/pedido/order_tracking_content.dart';
import 'package:torogo/models/order.dart';

import 'map_tile.dart';

Map<String, dynamic> timedOrder(String status) => {
  'id': 50,
  'status': status,
  'status_label': {
    'pending': 'Pendiente',
    'accepted': 'Aceptado',
    'preparing': 'En preparación',
    'ready': 'Listo para recoger',
    'picked_up': 'En camino',
    'delivered': 'Entregado',
    'cancelled': 'Cancelado',
    'rejected': 'Rechazado',
  }[status],
  'is_active': !['delivered', 'cancelled', 'rejected'].contains(status),
  'restaurant': {
    'id': 1,
    'name': 'Baruk',
    'address': 'Centro',
    'latitude': 14.1,
    'longitude': -89.1,
  },
  'items': [],
  'subtotal': '1.00',
  'delivery_fee': '2.00',
  'courier_fee': '1.50',
  'platform_fee': '0.50',
  'total': '3.00',
  'payment_method': 'cash',
  'created_at': '2026-10-31T07:00:00',
  'accepted_at': '2026-10-31T07:05:00',
  'ready_at': '2026-10-31T07:20:00',
  'picked_up_at': '2026-10-31T07:30:00',
  'delivered_at': '2026-10-31T08:00:00',
  'cancelled_at': '2026-10-31T07:35:00',
};

Widget trackingContent(Map<String, dynamic> json, {OrderArrival? arrival}) =>
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: OrderTrackingContent(
            order: Order.fromJson(json),
            arrival: arrival,
            cancelling: false,
            onCancel: () {},
            onChat: () {},
            closedMap: const SizedBox(),
          ),
        ),
      ),
    );

Future<void> openSection(WidgetTester tester, String label) async {
  final control = find.text(label);
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  expect(control.hitTestable(), findsOneWidget);
  await tester.tap(control);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('El cliente puede copiar el PIN desde el pedido pendiente', (
    tester,
  ) async {
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      trackingContent({...timedOrder('pending'), 'delivery_pin': '012345'}),
    );
    expect(find.text('PIN de entrega'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      expect(
        tester.widget<Text>(find.byKey(ValueKey('delivery-pin-$i'))).data,
        '012345'[i],
      );
    }
    await tester.ensureVisible(find.text('Copiar'));
    await tester.tap(find.text('Copiar'));
    await tester.pump();
    expect(copied, '012345');
    expect(find.text('PIN copiado'), findsOneWidget);
  });

  testWidgets('Muestra los minutos que faltan y calla cuando ya pasaron', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> show(int from, int to) async {
      final now = DateTime.now().add(const Duration(seconds: -1));
      await tester.pumpWidget(
        trackingContent(
          timedOrder('picked_up'),
          arrival: (
            from: now.add(Duration(minutes: from)),
            to: now.add(Duration(minutes: to)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(12, 18);
    expect(find.text('12–18 min'), findsOneWidget);
    expect(find.textContaining('Entre '), findsOneWidget);
    expect(find.text('Pedido #50 · Va hacia tu dirección'), findsOneWidget);
    expect(find.text('Baruk · 0 productos'), findsOneWidget);
    await show(-3, 4);
    expect(find.text('Menos de 4 min'), findsOneWidget);
    expect(find.textContaining('Antes de '), findsOneWidget);
    await show(-9, -1);
    expect(find.textContaining(' min'), findsNothing);
    expect(find.text('Va hacia tu dirección'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mientras cocinan vuelve a pedir la hora cada minuto', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    var ride = 20;
    final client = MockClient((request) async {
      if (request.url.host == 'tile.openstreetmap.org') return mapTile();
      String at(int minutes) => DateTime.now()
          .add(Duration(minutes: minutes, seconds: -1))
          .toUtc()
          .toIso8601String();
      return http.Response(
        jsonEncode({
          'order': {
            ...timedOrder('preparing'),
            'arrival': {'from': at(ride), 'to': at(ride + 9)},
          },
        }),
        200,
      );
    });
    addTearDown(client.close);
    await http.runWithClient(() async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const OrderTrackingScreen(orderId: 50),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('20–29 min'), findsOneWidget);
      ride = 35;
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(seconds: 10));
      }
      await tester.pumpAndSettle();
      expect(find.text('35–44 min'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });

  testWidgets('Pedir ayuda lleva el número del pedido', (tester) async {
    await tester.pumpWidget(trackingContent(timedOrder('delivered')));
    await openSection(tester, 'Pedir ayuda');
    expect(find.textContaining('#50'), findsOneWidget);
    expect(find.text('Mi pedido no llega'), findsOneWidget);
  });

  testWidgets('Muestra al motorista sin su número ni botón de llamar', (
    tester,
  ) async {
    await tester.pumpWidget(
      trackingContent({
        ...timedOrder('picked_up'),
        'courier': {
          'id': 2,
          'name': 'Carlos Mejía',
          'vehicle': 'Moto',
          'phone': '70123456',
        },
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('Carlos Mejía'), findsOneWidget);
    expect(find.text('Tu motorista · Moto'), findsOneWidget);
    expect(find.text('Llamar'), findsNothing);
    expect(find.textContaining('70123456'), findsNothing);
  });

  testWidgets('Sin motorista avisa primero y después deja cancelar', (
    tester,
  ) async {
    final cancel = find.text('Cancelar pedido');
    final looking = find.text('Seguimos buscando motorista');
    for (final (step, told, cancellable) in [
      (1, false, false),
      (2, true, false),
      (3, true, true),
    ]) {
      await tester.pumpWidget(
        trackingContent({...timedOrder('ready'), 'courier_wait_step': step}),
      );
      await tester.pumpAndSettle();
      expect(looking, told ? findsOneWidget : findsNothing);
      expect(cancel, cancellable ? findsOneWidget : findsNothing);
      expect(
        find.textContaining('Ya no podés cancelarlo'),
        told ? findsNothing : findsOneWidget,
      );
    }
  });

  testWidgets('El estado usa su propia hora y no inventa una fecha faltante', (
    tester,
  ) async {
    for (final entry in {
      'pending': '7:00 AM',
      'accepted': '7:05 AM',
      'preparing': null,
      'ready': '7:20 AM',
      'picked_up': '7:30 AM',
      'delivered': '8:00 AM',
      'cancelled': '7:35 AM',
      'rejected': '7:35 AM',
    }.entries) {
      final json = timedOrder(entry.key);
      await tester.pumpWidget(trackingContent(json));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('order-current-status')))
            .data,
        '${json['status_label']}${entry.value == null ? '' : ' · 31/10/2026 · ${entry.value}'}',
      );
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(
      trackingContent({...timedOrder('picked_up'), 'picked_up_at': null}),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('order-current-status')))
          .data,
      'En camino',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cancelar después de recoger conserva el recorrido realizado', (
    tester,
  ) async {
    await tester.pumpWidget(
      trackingContent({...timedOrder('cancelled'), 'delivered_at': null}),
    );
    await tester.pumpAndSettle();
    await openSection(tester, 'Recorrido del pedido');
    final labels = [
      'Pedido hecho',
      'El restaurante lo aceptó',
      'Listo para recoger',
      'En camino',
      'Cancelado',
    ];
    for (var i = 0; i < labels.length; i++) {
      expect(
        tester.widget<Text>(find.byKey(ValueKey('order-milestone-$i'))).data,
        labels[i],
      );
    }
    for (final hour in ['7:00', '7:05', '7:20', '7:30', '7:35']) {
      expect(find.text('31/10/2026 · $hour AM'), findsOneWidget);
    }
    expect(find.text('Entregado'), findsNothing);
    expect(find.textContaining('No tenés que pagar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('En compu el mapa va al lado y arranca ya encuadrado', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    final zooms = <String>{};
    final client = MockClient((request) async {
      if (request.url.host == 'tile.openstreetmap.org') {
        zooms.add(request.url.pathSegments.first);
        return mapTile();
      }
      if (request.url.path.endsWith('/location')) {
        return http.Response(
          '{"order_id":50,"courier_id":2,"status":"picked_up","location":null}',
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'order': {
            ...timedOrder('picked_up'),
            'delivery': {
              'address': 'Casa',
              'latitude': 14.2,
              'longitude': -89.2,
            },
          },
        }),
        200,
      );
    });
    addTearDown(client.close);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const OrderTrackingScreen(orderId: 50),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(TorogoMap)).dx, 420);
      // Dos acercamientos distintos dejaban el mapa gris hasta moverlo.
      expect(zooms, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets(
    'Cliente muestra GPS privado, oculta posiciones antiguas y detiene consultas al finalizar',
    (tester) async {
      SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
      var stale = false;
      var finished = false;
      var gpsRequests = 0;
      final client = MockClient((request) async {
        if (request.url.host == 'tile.openstreetmap.org') {
          return mapTile();
        }
        if (request.url.path.endsWith('/location')) {
          gpsRequests++;
          return http.Response(
            jsonEncode({
              'order_id': 40,
              'courier_id': finished ? null : 2,
              'status': finished ? 'delivered' : 'picked_up',
              'arrival': {
                for (final (key, minutes) in [('from', 6), ('to', 9)])
                  key: DateTime.now()
                      .add(Duration(minutes: minutes, seconds: -1))
                      .toUtc()
                      .toIso8601String(),
              },
              'location': finished
                  ? null
                  : {
                      'latitude': 14.15,
                      'longitude': -89.15,
                      'accuracy': 12,
                      'captured_at': DateTime.now()
                          .subtract(Duration(minutes: stale ? 5 : 0))
                          .toUtc()
                          .toIso8601String(),
                    },
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'order': {
              'id': 40,
              'status': finished ? 'delivered' : 'picked_up',
              'status_label': finished ? 'Entregado' : 'En camino',
              'is_active': !finished,
              'restaurant': {
                'id': 1,
                'name': 'Local',
                'address': 'Centro',
                'latitude': 14.1,
                'longitude': -89.1,
              },
              'delivery': {
                'address': 'Casa',
                'latitude': 14.2,
                'longitude': -89.2,
              },
              'courier': {'id': 2, 'name': 'Motorista'},
              'items': [],
              'subtotal': '1.00',
              'delivery_fee': '2.00',
              'courier_fee': '1.50',
              'platform_fee': '0.50',
              'total': '3.00',
              'payment_method': 'cash',
            },
          }),
          200,
        );
      });
      addTearDown(client.close);
      await http.runWithClient(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const OrderTrackingScreen(orderId: 40),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Ubicación en vivo'), findsOneWidget);
        // La ubicación afina la hora y une al motorista con los dos puntos.
        expect(find.text('6–9 min'), findsOneWidget);
        Iterable<LatLng> ends() => tester
            .widget<TorogoMap>(find.byType(TorogoMap))
            .lines
            .map((line) => line.points.last);
        expect(ends(), const [LatLng(14.1, -89.1), LatLng(14.2, -89.2)]);
        await tester.tap(find.byTooltip('Ver motorista en el mapa'));
        await tester.pump();
        expect(
          tester
              .widget<TorogoMap>(find.byType(TorogoMap))
              .points
              .any((p) => p.icon == AppIcons.motorcycle && p.latitude == 14.15),
          isTrue,
        );
        stale = true;
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TorogoMap>(find.byType(TorogoMap))
              .points
              .any((p) => p.icon == AppIcons.motorcycle),
          isFalse,
        );
        expect(find.text('Esperando ubicación'), findsOneWidget);
        expect(ends(), isEmpty);
        finished = true;
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('order-current-status')))
              .data,
          startsWith('Entregado'),
        );
        final stoppedAt = gpsRequests;
        await tester.pump(const Duration(seconds: 20));
        await tester.pumpAndSettle();
        expect(gpsRequests, stoppedAt);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }, () => client);
    },
  );

  for (final status in ['cancelled', 'rejected']) {
    testWidgets('Pedido $status en efectivo no indica un pago pendiente', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
      final client = MockClient(
        (request) async => request.url.host == 'tile.openstreetmap.org'
            ? mapTile()
            : http.Response(
                jsonEncode({
                  'order': {
                    'id': 35,
                    'status': status,
                    'status_label': status == 'cancelled'
                        ? 'Cancelado'
                        : 'Rechazado',
                    'is_active': false,
                    'restaurant': {
                      'id': 1,
                      'name': 'Local',
                      'address': 'Centro',
                      'latitude': 14.1,
                      'longitude': -89.1,
                    },
                    'items': [],
                    'subtotal': '1.00',
                    'delivery_fee': '2.00',
                    'courier_fee': '1.50',
                    'platform_fee': '0.50',
                    'total': '3.00',
                    'payment_method': 'cash',
                    'cancellation_reason': status == 'cancelled'
                        ? 'El restaurante no respondió a tiempo.'
                        : null,
                  },
                }),
                200,
              ),
      );
      addTearDown(client.close);
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const OrderTrackingScreen(orderId: 35),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('No tenés que pagar'), findsOneWidget);
        expect(find.text('Pagás en efectivo al recibir'), findsNothing);
        expect(find.text(r'$3.00'), findsOneWidget);
        if (status == 'cancelled') {
          expect(
            find.text('El restaurante no respondió a tiempo.'),
            findsOneWidget,
          );
        }
        await openSection(tester, 'Recorrido del pedido');
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('order-milestone-1')))
              .data,
          status == 'cancelled' ? 'Cancelado' : 'Rechazado',
        );
        expect(find.text('El restaurante lo aceptó'), findsNothing);
        expect(find.text('Listo para recoger'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }, () => client);
    });
  }

  testWidgets('Detalle conserva total, propina y mapa desplegable al finalizar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    final client = MockClient(
      (request) async => request.url.host == 'tile.openstreetmap.org'
          ? mapTile()
          : http.Response(
              jsonEncode({
                'order': {
                  'id': 28,
                  'status': 'delivered',
                  'status_label': 'Entregado',
                  'is_active': false,
                  'restaurant': {
                    'id': 1,
                    'name': 'Los Tres Cerditos con nombre largo',
                    'address': 'Centro',
                    'latitude': 14.1,
                    'longitude': -89.1,
                  },
                  'delivery': {
                    'address': 'Aguaje Escondido Cas Valle Nuevo',
                    'reference': 'Portón azul',
                    'latitude': 14.11,
                    'longitude': -89.11,
                  },
                  'courier': {
                    'id': 2,
                    'name':
                        'Motorizado con nombre muy largo para comprobar el espacio',
                  },
                  'items': [
                    {
                      'id': 1,
                      'name': 'Pupusa de queso',
                      'quantity': 3,
                      'unit_price': '1.00',
                      'subtotal': '3.00',
                    },
                  ],
                  'subtotal': '3.00',
                  'delivery_fee': '2.00',
                  'courier_fee': '1.50',
                  'platform_fee': '0.50',
                  'tip_amount': '1.00',
                  'total': '6.00',
                  'payment_method': 'cash',
                  'created_at': '2026-10-08T22:14:00',
                  'delivered_at': '2026-10-08T22:15:00',
                },
              }),
              200,
            ),
    );
    addTearDown(client.close);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: const OrderTrackingScreen(orderId: 28),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(r'$6.00'), findsOneWidget);
      expect(find.text('Total del pedido'), findsOneWidget);
      expect(find.text('Pagaste en efectivo'), findsOneWidget);
      await openSection(tester, 'Detalle del pedido');
      expect(find.text('Propina'), findsOneWidget);
      expect(find.text(r'$1.00'), findsOneWidget);
      expect(find.text('Portón azul'), findsNothing);
      expect(find.byType(TorogoMap), findsNothing);
      await openSection(tester, 'Entrega');
      expect(find.text('Portón azul'), findsOneWidget);
      expect(find.byType(TorogoMap), findsOneWidget);
      expect(
        find.text('flutter_map · © OpenStreetMap contributors'),
        findsOneWidget,
      );
      await openSection(tester, 'Recorrido del pedido');
      expect(find.text('Pedido hecho'), findsOneWidget);
      expect(find.text('El restaurante lo aceptó'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, () => client);
  });

  testWidgets(
    'Sin señal el cliente conserva su PIN; un 404 sí cierra el pedido',
    (tester) async {
      SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
      var status = 200;
      final client = MockClient((request) async {
        if (request.url.host == 'tile.openstreetmap.org') return mapTile();
        // Como en la vida real, la respuesta llega después de dibujar.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return http.Response(
          jsonEncode(
            status == 200
                ? {
                    'order': {
                      ...timedOrder('picked_up'),
                      'delivery_pin': '481902',
                    },
                  }
                : {'message': 'Falla $status'},
          ),
          status,
        );
      });
      addTearDown(client.close);
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const OrderTrackingScreen(orderId: 50),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        final pin = find.byKey(const ValueKey('delivery-pin-0'));
        expect(pin, findsOneWidget);
        expect(find.text('Sin conexión'), findsNothing);

        status = 503;
        await tester.tap(find.byTooltip('Actualizar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(pin, findsOneWidget);
        expect(find.text('Sin conexión'), findsOneWidget);

        status = 200;
        await tester.tap(find.byTooltip('Actualizar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(find.text('Sin conexión'), findsNothing);

        status = 404;
        await tester.tap(find.byTooltip('Actualizar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(pin, findsNothing);
        expect(find.text('Falla 404'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    },
  );
}
