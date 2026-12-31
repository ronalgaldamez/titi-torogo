import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/core/widgets/bottom_bar.dart';
import 'package:torogo/features/restaurante/dashboard/restaurant_images_editor.dart';
import 'package:torogo/features/restaurante/restaurante_shell.dart';

import 'restaurant_history_test.dart' show historyOrder;

void main() {
  // La ventana más angosta que cuenta como computadora, con letra normal,
  // grande y al doble; y una normal.
  for (final (size, scale) in const [
    (Size(1440, 900), 1.0),
    (Size(1000, 600), 1.0),
    (Size(1000, 700), 1.3),
    (Size(1000, 600), 2.0),
    // Una tablet con el teclado abierto.
    (Size(1024, 276), 1.0),
  ]) {
    testWidgets(
      'Restaurante en computadora: ${size.width.toInt()}x${size.height.toInt()} con letra x$scale',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
        var second = 'accepted';
        final client = MockClient((request) async {
          final path = request.url.path;
          if (request.method == 'PATCH' && path.contains('/orders/2')) {
            second = 'preparing';
          }
          if (request.method == 'PATCH') {
            return http.Response(
              jsonEncode({
                'order': {...historyOrder(2, second), 'status_label': ''},
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              if (path.endsWith('/restaurant/menu')) ...{
                'categories': [
                  {
                    'id': 1,
                    'name': 'Típicos',
                    'sort_order': 0,
                    'products': [
                      for (var id = 1; id <= 13; id++)
                        {
                          'id': id,
                          'name': 'Pupusa revuelta grande número $id',
                          'price': '1.00',
                          'is_available': id.isOdd,
                          'sort_order': id,
                        },
                    ],
                  },
                ],
                'uncategorized': <dynamic>[],
              } else ...{
                'restaurant': {
                  // Sin id en los pedidos: no se abre el tiempo real.
                  'id': path.endsWith('/restaurant/status') ? 1 : 0,
                  'name': 'Los Tres Cerditos',
                  'address': 'Centro',
                  'latitude': 14.1,
                  'longitude': -89.1,
                  'is_open': true,
                  'is_busy': false,
                  'estimated_delivery_minutes': 30,
                },
                'orders': [
                  {
                    ...historyOrder(3, 'ready'),
                    'status_label': '',
                    'pickup_pin': '482913',
                  },
                  {...historyOrder(2, second), 'status_label': ''},
                  {
                    ...historyOrder(1, 'pending'),
                    'status_label': '',
                    'acceptance_expires_at': DateTime.now()
                        .add(const Duration(minutes: 4))
                        .toIso8601String(),
                  },
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });
        addTearDown(client.close);
        Future<void> openTab(int index) async {
          final tab = find.byKey(ValueKey('local-side-$index'));
          await tester.ensureVisible(tab);
          await tester.pumpAndSettle();
          await tester.tap(tab);
        }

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
              home: RestauranteShell(onLogout: () {}),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(BottomBar), findsNothing);
          for (final (stage, order) in const [(0, 1), (1, 2), (2, 3)]) {
            expect(
              find.descendant(
                of: find.byKey(ValueKey('orders-column-$stage')),
                matching: find.text('#$order'),
              ),
              findsOneWidget,
              reason: 'pedido $order en la columna $stage',
            );
          }
          // El aviso de uno nuevo se ve en el menú, desde cualquier pantalla.
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('local-side-0')),
              matching: find.text('1'),
            ),
            findsOneWidget,
          );
          expect(find.text('Los Tres Cerditos'), findsWidgets);
          expect(tester.takeException(), isNull, reason: 'Pedidos');

          final start = find.text('Empezar a preparar');
          await tester.ensureVisible(start);
          await tester.pumpAndSettle();
          await tester.tap(start);
          await tester.pumpAndSettle();
          expect(second, 'preparing');
          expect(find.text('Listo para recoger'), findsOneWidget);

          await openTab(1);
          await tester.pumpAndSettle();
          expect(find.text('Página 1 de 2'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'Mi menú');
          await tester.enterText(find.byType(TextField), 'número 13');
          await tester.pumpAndSettle();
          expect(find.text('1 de 13 platos'), findsOneWidget);

          // Achicar la ventana no pierde la pestaña ni lo buscado.
          tester.view.physicalSize = const Size(390, 844);
          await tester.pumpAndSettle();
          expect(find.byType(BottomBar), findsOneWidget);
          expect(find.text('1 de 13 platos'), findsOneWidget);
          expect(find.byType(FloatingActionButton), findsOneWidget);
          tester.view.physicalSize = size;
          await tester.pumpAndSettle();

          await openTab(2);
          await tester.pumpAndSettle();
          expect(find.text('Cambiar portada'), findsOneWidget);
          expect(find.text('Cambiar logo'), findsOneWidget);
          expect(find.text('Cerrar sesión'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'Mi local');

          // La foto elegida y sin guardar vive en este estado.
          final photos = tester.state(find.byType(RestaurantImagesEditor));
          tester.view.physicalSize = const Size(390, 844);
          await tester.pumpAndSettle();
          expect(
            tester.state(find.byType(RestaurantImagesEditor)),
            same(photos),
          );
        }, () => client);
      },
    );
  }
}
