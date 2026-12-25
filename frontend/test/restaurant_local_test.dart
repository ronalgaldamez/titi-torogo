import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/features/restaurante/dashboard/dashboard_screen.dart';
import 'package:torogo/features/restaurante/dashboard/restaurant_images_editor.dart';

void main() {
  testWidgets(
    'Mi local conserva estados, tiempo real del servidor y errores al guardar',
    (tester) async {
      tester.view.physicalSize = const Size(320, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
      var open = true;
      var busy = false;
      var fail = false;
      final client = MockClient((request) async {
        expect(request.url.path.endsWith('/restaurant/status'), isTrue);
        if (request.method == 'PATCH') {
          if (fail) {
            return http.Response('{"message":"No se pudo guardar"}', 503);
          }
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body.keys, containsAll(['is_open', 'is_busy']));
          open = body['is_open'] as bool;
          busy = body['is_busy'] as bool;
        }
        return http.Response(
          jsonEncode({
            'restaurant': {
              'id': 1,
              'name': 'Los Tres Cerditos con nombre largo',
              'description': 'Carnes, parrilladas y típicos.',
              'address': 'Centro',
              'latitude': 14.1,
              'longitude': -89.1,
              'is_open': open,
              'is_busy': busy,
              'estimated_delivery_minutes': busy ? 45 : 31,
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
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const DashboardScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Abierto'), findsOneWidget);
        final cover = tester.getRect(
          find.byKey(const ValueKey('local-cover-frame')),
        );
        final logo = tester.getRect(
          find.byKey(const ValueKey('local-logo-frame')),
        );
        expect(cover.left, 0);
        expect(cover.width, 320);
        expect(logo.left, 16);
        expect(logo.top, closeTo(cover.bottom - 34, 0.1));
        expect(find.text('Los Tres Cerditos con nombre largo'), findsOneWidget);
        expect(tester.takeException(), isNull);

        Future<void> reveal(Finder target) async {
          final scrollable = find.byType(Scrollable).first;
          tester.state<ScrollableState>(scrollable).position.jumpTo(0);
          await tester.pumpAndSettle();
          for (
            var attempt = 0;
            attempt < 30 && target.hitTestable().evaluate().isEmpty;
            attempt++
          ) {
            await tester.drag(scrollable, const Offset(0, -180));
            await tester.pumpAndSettle();
          }
          expect(target.hitTestable(), findsOneWidget);
        }

        await reveal(find.byKey(const ValueKey('local-delivery-time')));
        expect(find.text('31 min'), findsOneWidget);
        Future<void> toggle(String key) async {
          final tile = find.byKey(ValueKey(key));
          await reveal(tile);
          await tester.tap(tile);
          await tester.pumpAndSettle();
        }

        await toggle('local-busy');
        expect(busy, isTrue);
        await reveal(find.byKey(const ValueKey('local-delivery-time')));
        expect(find.text('45 min'), findsOneWidget);
        await toggle('local-open');
        expect(open, isFalse);
        await reveal(find.byKey(const ValueKey('local-busy')));
        expect(
          tester
              .widget<Switch>(
                find.descendant(
                  of: find.byKey(const ValueKey('local-busy')),
                  matching: find.byType(Switch),
                ),
              )
              .onChanged,
          isNull,
        );
        expect(find.text('Cerrado'), findsOneWidget);
        expect(
          find.text('No aparecés en la app ni te llegan pedidos'),
          findsOneWidget,
        );
        tester
            .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
            .clearSnackBars();
        await tester.pumpAndSettle();
        fail = true;
        await toggle('local-open');
        expect(open, isFalse);
        expect(
          tester
              .widget<Switch>(
                find.descendant(
                  of: find.byKey(const ValueKey('local-open')),
                  matching: find.byType(Switch),
                ),
              )
              .value,
          isFalse,
        );
        expect(find.text('No se pudo guardar'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );
  testWidgets('Mi local valida y guarda mínimo y máximo de preparación', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    var minimum = 30;
    var maximum = 30;
    var saves = 0;
    final client = MockClient((request) async {
      if (request.method == 'PATCH') {
        saves++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['is_open'], isTrue);
        expect(body['is_busy'], isFalse);
        minimum = body['prep_time_min_minutes'] as int;
        maximum = body['prep_time_max_minutes'] as int;
      }
      return http.Response(
        jsonEncode({
          'restaurant': {
            'id': 1,
            'name': 'Local',
            'address': 'Centro',
            'latitude': 14.1,
            'longitude': -89.1,
            'is_open': true,
            'is_busy': false,
            'estimated_delivery_minutes': maximum,
            'prep_time_min_minutes': minimum,
            'prep_time_max_minutes': maximum,
            'estimated_prep_min_minutes': minimum,
            'estimated_prep_max_minutes': maximum,
          },
        }),
        200,
      );
    });
    addTearDown(client.close);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: const DashboardScreen()),
      );
      await tester.pumpAndSettle();
      final edit = find.byKey(const ValueKey('edit-preparation'));
      for (
        var attempt = 0;
        attempt < 30 && edit.hitTestable().evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -180));
        await tester.pumpAndSettle();
      }
      expect(edit.hitTestable(), findsOneWidget);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('prep-minimum')), '25');
      await tester.enterText(find.byKey(const ValueKey('prep-maximum')), '15');
      await tester.tap(find.text('Guardar tiempo'));
      await tester.pumpAndSettle();
      expect(
        find.text('El máximo debe ser igual o mayor al mínimo.'),
        findsOneWidget,
      );
      expect(saves, 0);
      await tester.enterText(find.byKey(const ValueKey('prep-minimum')), '1');
      await tester.enterText(find.byKey(const ValueKey('prep-maximum')), '30');
      await tester.tap(find.text('Guardar tiempo'));
      await tester.pumpAndSettle();
      expect(find.text('Usá entre 10 y 45 minutos.'), findsOneWidget);
      expect(saves, 0);
      await tester.enterText(find.byKey(const ValueKey('prep-minimum')), '10');
      await tester.enterText(find.byKey(const ValueKey('prep-maximum')), '46');
      await tester.tap(find.text('Guardar tiempo'));
      await tester.pumpAndSettle();
      expect(find.text('Usá entre 10 y 45 minutos.'), findsOneWidget);
      expect(saves, 0);
      await tester.enterText(find.byKey(const ValueKey('prep-minimum')), '15');
      await tester.enterText(find.byKey(const ValueKey('prep-maximum')), '25');
      await tester.tap(find.text('Guardar tiempo'));
      await tester.pumpAndSettle();
      expect(saves, 1);
      expect(find.text('15–25 min'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Sin conexión en Mi local se puede cerrar sesión', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    var logouts = 0;
    final client = MockClient(
      (_) async => http.Response('{"message":"Sin conexión"}', 503),
    );
    addTearDown(client.close);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: DashboardScreen(onLogout: () => logouts++),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No pudimos cargar tu local'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('restaurant-local-logout')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, cerrar sesión'));
      await tester.pumpAndSettle();
      expect(logouts, 1);
    }, () => client);
  });

  testWidgets('El estado del local se pone al día solo y sin perder nada', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var open = true;
    var down = true;
    Completer<void>? slow;
    final seen = <bool>[];
    http.Response status(bool isOpen) => http.Response(
      jsonEncode({
        'restaurant': {
          'id': 1,
          'name': 'Local',
          'address': 'Centro',
          'latitude': 14.1,
          'longitude': -89.1,
          'is_open': isOpen,
          'is_busy': false,
          'estimated_delivery_minutes': 30,
        },
      }),
      200,
    );
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/categories')) {
        return http.Response('{"categories":[],"selected_ids":[]}', 200);
      }
      if (down) return http.Response('{"message":"Sin conexión"}', 503);
      if (request.method == 'PATCH') {
        open = (jsonDecode(request.body) as Map)['is_open'] as bool;
        return status(open);
      }
      final answer = status(open);
      await slow?.future;
      return answer;
    });
    addTearDown(client.close);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: DashboardScreen(onRestaurant: (r) => seen.add(r.isOpen)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No pudimos cargar tu local'), findsOneWidget);

      // Volvió la señal: carga sola.
      down = false;
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(seen, [true]);

      // Lo cerraron desde otro teléfono.
      open = false;
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('Cerrado'), findsOneWidget);
      expect(seen.last, isFalse);

      // Una consulta lenta que salió antes no deshace lo que se guardó.
      slow = Completer<void>();
      await tester.pump(const Duration(minutes: 1));
      await tester.tap(find.byKey(const ValueKey('local-open')));
      await tester.pumpAndSettle();
      expect(open, isTrue);
      slow!.complete();
      slow = null;
      await tester.pumpAndSettle();
      expect(find.text('Abierto'), findsOneWidget);
      expect(seen.last, isTrue);

      // Volver sin guardar conserva el editor, y con él la foto elegida.
      final editor = tester.state(find.byType(RestaurantImagesEditor));
      await tester.ensureVisible(
        find.byKey(const ValueKey('local-categories')),
      );
      await tester.tap(find.byKey(const ValueKey('local-categories')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
          .clearSnackBars();
      await tester.pumpAndSettle();

      // Si falla el reloj no molesta; si lo pidió la persona, se avisa.
      down = true;
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('Sin conexión'), findsNothing);
      unawaited(
        tester
            .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
            .show(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sin conexión'), findsOneWidget);
      expect(tester.state(find.byType(RestaurantImagesEditor)), same(editor));
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
