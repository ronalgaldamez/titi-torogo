import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/app_icons.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/features/restaurante/menu/restaurant_menu_screen.dart';
import 'package:torogo/features/restaurante/pedidos/orders_screen.dart';
import 'package:torogo/features/restaurante/restaurante_shell.dart';
import 'package:torogo/features/shared/brand_widgets.dart';

Map<String, dynamic> product(int id) => {
  'id': id,
  'name': 'Pláto $id',
  'price': '1.00',
  'is_available': id.isOdd,
  'sort_order': id,
  if (id == 1) 'image_url': 'https://example.test/plato-1.jpg',
};

void main() {
  testWidgets('Menú de 50 platos busca, pagina y filtra sin recargar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      if (request.method == 'PATCH') {
        return http.Response('{"message":"No se pudo guardar"}', 503);
      }
      return http.Response(
        jsonEncode({
          'categories': [
            {
              'id': 1,
              'name': 'Típicos',
              'sort_order': 0,
              'products': [for (var id = 1; id <= 49; id++) product(id)],
            },
          ],
          'uncategorized': [product(50)],
        }),
        200,
      );
    });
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
          home: const RestaurantMenuScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Carga inicial del menú');
      expect(find.text('50 de 50 platos'), findsOneWidget);
      final photo = tester.widget<Image>(find.byType(Image).first);
      expect(
        (photo.image as NetworkImage).url,
        'https://example.test/plato-1.jpg',
      );
      expect(find.byIcon(AppIcons.food), findsWidgets);
      await tester.ensureVisible(find.text('Típicos').first);
      await tester.tap(find.text('Típicos').first);
      await tester.pumpAndSettle();
      expect(find.text('Editar plato'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Pláto 1'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final firstFilter = find.byKey(const ValueKey('menu-availability-0'));
      expect(
        tester.getTopLeft(firstFilter).dx,
        tester.getTopLeft(find.byType(TextField)).dx,
      );
      expect(
        tester.getTopRight(find.text('50 de 50 platos')).dx,
        tester.getTopRight(find.byType(TextField)).dx,
      );
      await tester.scrollUntilVisible(
        find.byTooltip('Página siguiente'),
        250,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('menu-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Página 1 de 7'), findsOneWidget);
      await tester.tap(find.byTooltip('Página siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('Página 2 de 7'), findsOneWidget);
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'plato 50');
      await tester.pumpAndSettle();
      expect(find.text('1 de 50 platos'), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason: 'Búsqueda y selector de categoría',
      );
      expect(find.textContaining('Pláto 50'), findsOneWidget);
      await tester.ensureVisible(find.text('Limpiar filtros'));
      await tester.tap(find.text('Limpiar filtros'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('menu-category-filter')),
      );
      await tester.tap(find.byKey(const ValueKey('menu-category-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('menu-category-0')));
      await tester.pumpAndSettle();
      int count(int filter) => tester
          .widget<FilterPill>(find.byKey(ValueKey('menu-availability-$filter')))
          .count!;
      expect(count(0), 1);
      expect(count(1) + count(2), 1);
      expect(find.textContaining('Pláto 50'), findsOneWidget);
      expect(find.text('1 de 50 platos'), findsOneWidget);
      await tester.tap(find.text('Limpiar filtros'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('menu-availability-2')),
      );
      await tester.tap(find.byKey(const ValueKey('menu-availability-2')));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Filtro de disponibilidad',
      );
      expect(
        tester
            .widget<FilterPill>(
              find.byKey(const ValueKey('menu-availability-2')),
            )
            .selected,
        isTrue,
      );
      expect(find.text('25 de 50 platos'), findsOneWidget);
      expect(requests, 1);
      await tester.ensureVisible(find.byType(Switch).first);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(find.text('No se pudo guardar'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
      expect(find.text('Agregar plato').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Pedidos conserva todas las etapas y acciones de cocina', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      return http.Response(
        jsonEncode({
          'restaurant': {'id': 0},
          'orders': [
            for (final entry in {
              1: 'pending',
              2: 'accepted',
              3: 'preparing',
              5: 'picked_up',
              4: 'ready',
            }.entries)
              {
                'id': entry.key,
                'status': entry.value,
                if (entry.value == 'ready') 'pickup_pin': '012345',
                if (entry.value == 'pending')
                  'acceptance_expires_at': DateTime.now()
                      .add(const Duration(minutes: 5))
                      .toUtc()
                      .toIso8601String(),
                'status_label': entry.value,
                'is_active': true,
                'restaurant': {
                  'id': 1,
                  'name': 'Local',
                  'address': 'Centro',
                  'latitude': 14.1,
                  'longitude': -89.1,
                },
                'delivery': {
                  'address': 'Casa',
                  'reference': 'Portón azul',
                  'latitude': 14.1,
                  'longitude': -89.1,
                },
                'items': [
                  {
                    'id': 1,
                    'name': 'Pupusa',
                    'unit_price': '1.00',
                    'quantity': 1,
                    'subtotal': '1.00',
                  },
                ],
                'notes': 'Sin cebolla',
                'subtotal': '1.00',
                'delivery_fee': '2.00',
                'courier_fee': '1.50',
                'platform_fee': '0.50',
                'tip_amount': '1.00',
                'total': '4.00',
                'payment_method': 'cash',
              },
          ],
        }),
        200,
      );
    });
    addTearDown(client.close);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light().copyWith(
            visualDensity: VisualDensity.standard,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: const OrdersScreen(),
        ),
      );
      await tester.pumpAndSettle();
      final tabs = [
        for (var index = 0; index < 3; index++)
          find.byKey(ValueKey('restaurant-stage-$index')),
      ];
      final positions = tabs.map(tester.getTopLeft).toList();
      expect(positions[0].dy, positions[1].dy);
      expect(positions[1].dy, positions[2].dy);
      Future<void> revealTab(Finder tab) async {
        await Scrollable.ensureVisible(tester.element(tab), alignment: 0.5);
        await tester.pumpAndSettle();
      }

      for (final tab in tabs) {
        await revealTab(tab);
        expect(tab.hitTestable(), findsOneWidget);
        expect(tester.getSize(tab).height, greaterThanOrEqualTo(48));
      }
      expect(tester.widget<FilterPill>(tabs[0]).selected, isTrue);
      expect(tester.widget<FilterPill>(tabs[1]).count, 2);
      expect(find.text('Aceptar'), findsOneWidget);
      expect(find.text('Tiempo para aceptar'), findsOneWidget);
      expect(find.text('Pupusa'), findsOneWidget);
      expect(find.text('Nota del cliente: Sin cebolla'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Tiempo para aceptar'), findsOneWidget);
      expect(find.text('en platos'), findsOneWidget);
      expect(find.text(r'$4.00'), findsNothing);
      await revealTab(tabs[1]);
      await tester.tap(tabs[1]);
      await tester.pumpAndSettle();
      expect(find.text('Empezar a preparar'), findsOneWidget);
      final readyButton = find.widgetWithText(
        FilledButton,
        'Listo para recoger',
      );
      await tester.scrollUntilVisible(
        readyButton,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(readyButton),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      expect(readyButton.hitTestable(), findsOneWidget);
      expect(tester.widget<FilledButton>(readyButton).onPressed, isNotNull);
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await revealTab(tabs[2]);
      await tester.tap(tabs[2]);
      await tester.pumpAndSettle();
      expect(find.textContaining('Esperando motorista'), findsOneWidget);
      expect(find.text('PIN de recogida'), findsOneWidget);
      expect(find.text('012 345'), findsOneWidget);
      // El que espera motorista va antes que el que ya se llevaron.
      final cards =
          tester.widget<ListView>(find.byType(ListView).first).childrenDelegate
              as SliverChildListDelegate;
      expect(
        cards.children.map((card) => card.key).whereType<ValueKey<int>>(),
        const [ValueKey(4), ValueKey(5)],
      );
      await tester.scrollUntilVisible(
        find.textContaining('El motorista ya lo recogió'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('El motorista ya lo recogió'), findsOneWidget);
      expect(find.byIcon(AppIcons.check), findsOneWidget);
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      final readyOrderDetail = find.descendant(
        of: find.byKey(const PageStorageKey('restaurant-detail-4')),
        matching: find.text('Ver detalle del pedido'),
      );
      await tester.scrollUntilVisible(
        readyOrderDetail,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(readyOrderDetail),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      expect(readyOrderDetail.hitTestable(), findsOneWidget);
      await tester.tap(readyOrderDetail);
      await tester.pumpAndSettle();
      expect(find.text('Referencia: Portón azul'), findsOneWidget);
      expect(find.text('Propina al motorista'), findsOneWidget);
      expect(find.text(r'$4.00'), findsOneWidget);
      expect(requests, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });

  testWidgets('Cocina recupera pedidos sin avisos de Reverb', (tester) async {
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger = tester.binding.defaultBinaryMessenger;
    final notifications = <int>[];
    final bodies = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'show') {
        notifications.add(call.arguments['id'] as int);
        bodies.add(call.arguments['body'] as String);
      }
      return switch (call.method) {
        'initialize' || 'requestNotificationsPermission' => true,
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var requests = 0;
    var arrived = false;
    final client = MockClient((request) async {
      expectSync(request.url.path, endsWith('/restaurant/orders'));
      requests++;
      return http.Response(
        jsonEncode({
          'restaurant': {'id': 0},
          'orders': [
            if (arrived)
              {
                'id': 42,
                'status': 'pending',
                'status_label': 'Pendiente',
                'is_active': true,
                'restaurant': {
                  'id': 7,
                  'name': 'Local',
                  'address': 'Centro',
                  'latitude': 14.1,
                  'longitude': -89.1,
                },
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
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: OrdersScreen()));
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(find.text('#42'), findsNothing);

      arrived = true;
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(requests, 2);
      expect(find.text('#42'), findsOneWidget);
      expect(notifications, [42]);
      // Los platos, igual que la tarjeta; no el total con envío.
      expect(bodies.single, contains(r'$4.00'));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 15));
      expect(requests, 2);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(requests, 3);
      expect(find.text('#42'), findsOneWidget);
      expect(notifications, [42]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });

  for (final (width, scale) in [(320.0, 1.3), (320.0, 2.0), (360.0, 2.0)]) {
    testWidgets('Con letra x$scale en $width se lee el número y «Aceptar»', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'restaurant': {'id': 0},
            'orders': [
              for (final (id, status) in [
                (1234, 'pending'),
                (1235, 'ready'),
                (1236, 'picked_up'),
              ])
                {
                  'id': id,
                  'status': status,
                  'status_label': status,
                  'is_active': true,
                  'restaurant': {
                    'id': 7,
                    'name': 'Local',
                    'address': 'Centro',
                    'latitude': 14.1,
                    'longitude': -89.1,
                  },
                  'subtotal': '4.00',
                  'delivery_fee': '2.00',
                  'courier_fee': '1.50',
                  'platform_fee': '0.50',
                  'total': '6.00',
                  'payment_method': 'cash',
                  'created_at': '2026-10-06T09:00:00-06:00',
                  if (status == 'picked_up')
                    'picked_up_at': '2026-10-07T12:00:00-06:00',
                },
            ],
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
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const OrdersScreen(),
          ),
        );
        await tester.pumpAndSettle();
        // Una sola línea: 22 px de letra, con su aire.
        final oneLine = lessThan(22 * scale * 1.8);
        expect(tester.getSize(find.text('#1234')).height, oneLine);
        final accept = find.text('Aceptar');
        // Lo que mide en pantalla, ya achicado, contra lo que pide.
        expect(
          tester.getRect(accept).width / tester.getSize(accept).width,
          greaterThan(.9),
        );
        final ready = find.byKey(const ValueKey('restaurant-stage-2'));
        await tester.ensureVisible(ready);
        await tester.pumpAndSettle();
        await tester.tap(ready);
        await tester.pumpAndSettle();
        expect(tester.getSize(find.text('#1235')).height, oneLine);
        await tester.scrollUntilVisible(
          find.textContaining('El motorista ya lo recogió\n07/10/2026'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }

  testWidgets(
    'Primero va el que vence antes y se ve si el local está cerrado',
    (tester) async {
      SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
      var down = false;
      final client = MockClient((request) async {
        if (down) return http.Response('', 503);
        if (request.url.path.endsWith('/restaurant/menu')) {
          return http.Response('{"categories":[],"uncategorized":[]}', 200);
        }
        if (request.url.path.endsWith('/restaurant/status')) {
          return http.Response(
            jsonEncode({
              'restaurant': {
                'id': 7,
                'name': 'Local',
                'address': 'Centro',
                'latitude': 14.1,
                'longitude': -89.1,
                'is_open': false,
                'is_busy': false,
                'estimated_delivery_minutes': 25,
              },
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'restaurant': {'id': 0},
            'orders': [
              for (final (id, seconds) in [(42, 280), (41, 60)])
                {
                  'id': id,
                  'status': 'pending',
                  'status_label': 'Pendiente',
                  'is_active': true,
                  'acceptance_expires_at': DateTime.now()
                      .add(Duration(seconds: seconds))
                      .toUtc()
                      .toIso8601String(),
                  'restaurant': {
                    'id': 7,
                    'name': 'Local',
                    'address': 'Centro',
                    'latitude': 14.1,
                    'longitude': -89.1,
                  },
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
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const RestauranteShell(onLogout: null),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('#41')).dy,
          lessThan(tester.getTopLeft(find.text('#42')).dy),
        );
        expect(find.text('Se vence pronto'), findsOneWidget);

        down = true;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.text('#41'), findsOneWidget);
        expect(
          find.text('Sin conexión: pueden faltar pedidos'),
          findsOneWidget,
        );

        down = false;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cerrado: no te llegan pedidos'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('local-open')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    },
  );
}
