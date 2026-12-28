import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/app_icons.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/features/cliente/carrito/cart_provider.dart';
import 'package:torogo/features/cliente/pedido/checkout_screen.dart';
import 'package:torogo/features/cliente/pedido/order_sent_screen.dart';
import 'package:torogo/features/cliente/pedido/pending_order_storage.dart';
import 'package:torogo/models/product.dart';

void main() {
  for (final int status in <int>[201, 200, 422, 500, 0, -1]) {
    testWidgets(
      'El checkout conserva total e intento (respuesta $status; 0=corte, -1=timeout)',
      (WidgetTester tester) async {
        if (status == 201) {
          tester.view.physicalSize = const Size(320, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
        }
        SharedPreferences.setMockInitialValues(<String, Object>{
          'torogo_token': 'token-de-prueba',
        });
        final ProviderContainer container = ProviderContainer();
        addTearDown(container.dispose);
        await tester.runAsync(() async {
          await container
              .read(cartProvider.notifier)
              .add(
                const Product(
                  id: 3,
                  name: 'Sub de pollo',
                  price: '4.00',
                  isAvailable: true,
                  sortOrder: 0,
                ),
                restaurantId: 7,
                restaurantName: 'Nombre guardado en el carrito',
              );
        });

        final Map<String, dynamic> restaurant = <String, dynamic>{
          'id': 7,
          'name': 'Restaurante confirmado',
          'address': 'Dirección del restaurante',
          'latitude': 14.1,
          'longitude': -89.1,
          'is_open': true,
          'is_busy': false,
          'estimated_delivery_minutes': 30,
          'delivery_fee': '2.00',
        };
        final Map<String, dynamic> address = <String, dynamic>{
          'id': 1,
          'label': 'Casa',
          'address': 'Dirección del cliente',
          'latitude': 14.2,
          'longitude': -89.2,
          'is_default': true,
          'delivery_version': 'version-confirmada',
        };
        final Map<String, dynamic> serverOrder = <String, dynamic>{
          'id': 42,
          'status': 'pending',
          'status_label': 'Pendiente',
          'is_active': true,
          'restaurant': restaurant,
          'delivery': address,
          'items': <dynamic>[],
          'subtotal': '5.25',
          'delivery_fee': '2.00',
          'courier_fee': '1.50',
          'platform_fee': '0.50',
          'total': '8.25',
          'tip_amount': '1.00',
          'payment_method': 'cash',
        };
        int submissions = 0;
        Map<String, dynamic>? originalBody;
        final MockClient client = MockClient((http.Request request) async {
          // Los mosaicos del mapa de la dirección no se piden en pruebas.
          if (request.url.host == 'tile.openstreetmap.org') {
            return http.Response('', 404);
          }
          if (request.method == 'GET' && request.url.path.endsWith('/me')) {
            return http.Response(jsonEncode(<String, int>{'id': 9}), 200);
          }
          if (request.method == 'GET' &&
              request.url.path.endsWith('/addresses')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'addresses': <Map<String, dynamic>>[address],
              }),
              200,
            );
          }
          if (request.method == 'GET' &&
              request.url.path.endsWith('/restaurants/7')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'restaurant': restaurant,
                'categories': <dynamic>[
                  <String, dynamic>{
                    'id': 1,
                    'name': 'Menú',
                    'sort_order': 0,
                    'products': <dynamic>[
                      for (final (id, name, available) in <(int, String, bool)>[
                        (3, 'Sub de pollo', true),
                        (8, 'Horchata', true),
                        (9, 'Agotado', false),
                      ])
                        <String, dynamic>{
                          'id': id,
                          'name': name,
                          'price': id == 3 ? '4.00' : '1.75',
                          'is_available': available,
                          'sort_order': id,
                        },
                    ],
                  },
                ],
              }),
              200,
            );
          }
          if (request.method == 'POST' &&
              request.url.path.endsWith('/orders/recover')) {
            expect(jsonDecode(request.body), <String, dynamic>{
              'idempotency_key': originalBody!['idempotency_key'],
            });
            return http.Response(
              jsonEncode(<String, dynamic>{
                'order': status == -1 ? null : serverOrder,
              }),
              200,
            );
          }
          if (request.method == 'POST' &&
              request.url.path.endsWith('/orders')) {
            submissions++;
            final Map<String, dynamic> body =
                jsonDecode(request.body) as Map<String, dynamic>;
            final PendingOrder? saved = await PendingOrderStorage().load(9);
            // La solicitud ya debe estar guardada ANTES de viajar a la API.
            expect(saved!.body, body);
            originalBody ??= body;
            if (submissions == 1) {
              expect(body, originalBody);
            } else {
              expect(
                body['idempotency_key'],
                isNot(originalBody!['idempotency_key']),
              );
            }
            expect(body['items'], <Map<String, dynamic>>[
              <String, dynamic>{
                'product_id': submissions == 1 ? 3 : 4,
                'quantity': 1,
                'expected_unit_price': submissions == 1 ? '4.00' : '5.50',
              },
            ]);
            expect(body['notes'], submissions == 1 ? 'Sin cebolla' : isNotNull);
            expect(body.containsKey('total'), isFalse);
            expect(body['tip_amount'], '1.00');
            expect(body['expected_delivery_fee'], '2.00');
            expect(body['expected_address_version'], 'version-confirmada');
            if (submissions == 1 && status == 422) {
              return http.Response(
                jsonEncode({
                  'errors': {
                    'courier': [
                      'Por ahora no hay motoristas disponibles. Tu carrito sigue guardado; intentá en unos minutos.',
                    ],
                  },
                }),
                422,
              );
            }
            if (submissions == 1 && status == -1) {
              return Completer<http.Response>().future;
            }
            if (submissions == 1 && status == 0) {
              throw http.ClientException(
                'El servidor guardó el pedido, pero se perdió la respuesta',
              );
            }
            if (submissions == 1 && status == 500) {
              return http.Response(
                '{"message":"Falló la notificación después de guardar"}',
                500,
              );
            }
            return http.Response(
              jsonEncode(<String, dynamic>{'order': serverOrder}),
              submissions > 1 ? 200 : status,
            );
          }
          fail('Petición inesperada: ${request.method} ${request.url}');
        });
        addTearDown(client.close);

        await http.runWithClient(() async {
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: AppTheme.light(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(status == 201 ? 1.2 : 1),
                  ),
                  child: child!,
                ),
                home: const CheckoutScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text(r'$6.00'), findsOneWidget);
          expect(find.text('Tu pedido'), findsOneWidget);
          // Sugiere lo disponible que todavía no está en el carrito.
          expect(find.byTooltip('Agregar Horchata'), findsOneWidget);
          expect(find.byTooltip('Agregar Sub de pollo'), findsNothing);
          expect(find.byTooltip('Agregar Agotado'), findsNothing);
          final notes = find.byKey(const ValueKey('checkout-notes'));
          await tester.scrollUntilVisible(
            notes,
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.enterText(notes, '  Sin cebolla ');
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.text('Propina al motorista'),
            120,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('Propina al motorista'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.text('Resumen'),
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(find.text('Resumen'));
          await tester.pumpAndSettle();
          expect(find.text('Resumen').hitTestable(), findsOneWidget);
          expect(find.byIcon(AppIcons.forward), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (status == 201) {
            await tester.scrollUntilVisible(
              find.widgetWithText(ChoiceChip, 'Otro monto'),
              -100,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(find.widgetWithText(ChoiceChip, 'Otro monto'));
            await tester.pumpAndSettle();
            await tester.enterText(
              find.widgetWithText(TextField, 'Propina personalizada'),
              '-1',
            );
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<FilledButton>(
                    find.widgetWithText(FilledButton, 'Hacer pedido'),
                  )
                  .onPressed,
              isNull,
            );
            await tester.enterText(
              find.widgetWithText(TextField, 'Propina personalizada'),
              '1.234',
            );
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<FilledButton>(
                    find.widgetWithText(FilledButton, 'Hacer pedido'),
                  )
                  .onPressed,
              isNull,
            );
            await tester.enterText(
              find.widgetWithText(TextField, 'Propina personalizada'),
              '1,25',
            );
            await tester.pumpAndSettle();
            expect(find.text(r'$7.25'), findsOneWidget);
          }
          await tester.ensureVisible(find.widgetWithText(ChoiceChip, r'$1.00'));
          await tester.tap(find.widgetWithText(ChoiceChip, r'$1.00'));
          await tester.pumpAndSettle();
          expect(find.text(r'$7.00'), findsOneWidget);

          final Finder confirm = find.widgetWithText(
            FilledButton,
            'Hacer pedido',
          );
          final Rect confirmPosition = tester.getRect(confirm);
          expect(confirm.hitTestable(), findsOneWidget);
          expect(
            find.ancestor(
              of: confirm,
              matching: find.byType(SingleChildScrollView),
            ),
            findsNothing,
          );
          await tester.drag(
            find.byType(SingleChildScrollView).first,
            const Offset(0, -300),
          );
          await tester.pumpAndSettle();
          expect(tester.getRect(confirm), confirmPosition);
          await tester.tap(confirm);
          await tester.pumpAndSettle();

          if (status == 422) {
            expect(find.byType(OrderSentScreen), findsNothing);
            expect(
              find.text(
                'Por ahora no hay motoristas disponibles. Tu carrito sigue guardado; intentá en unos minutos.',
              ),
              findsOneWidget,
            );
            expect(container.read(cartProvider).quantityOf(3), 1);
            expect(find.text('Recuperar pedido'), findsNothing);
            expect(confirm.hitTestable(), findsOneWidget);
            expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
            await tester.runAsync(() async {
              expect(await PendingOrderStorage().load(9), isNull);
            });
            expect(submissions, 1);
            expect(tester.takeException(), isNull);
            return;
          }

          ProviderContainer activeContainer = container;
          if (status <= 0 || status == 500) {
            expect(find.byType(OrderSentScreen), findsNothing);
            expect(submissions, 1);
            await tester.runAsync(() async {
              expect((await PendingOrderStorage().load(9))!.body, originalBody);
            });
            expect(
              find
                  .widgetWithText(FilledButton, 'Recuperar pedido')
                  .hitTestable(),
              findsOneWidget,
            );
            expect(find.text('Recuperar pedido'), findsOneWidget);
            expect(container.read(cartProvider).isNotEmpty, isTrue);

            if (status == 500) {
              // Si se edito el carrito fuera del checkout, el reintento sigue
              // siendo el original y no borra las nuevas modificaciones.
              await tester.runAsync(() async {
                await container
                    .read(cartProvider.notifier)
                    .add(
                      const Product(
                        id: 3,
                        name: 'Sub de pollo',
                        price: '4.00',
                        isAvailable: true,
                        sortOrder: 0,
                      ),
                      restaurantId: 7,
                      restaurantName: 'Nombre guardado en el carrito',
                    );
              });
            }

            // Simula salir y reiniciar: nueva pantalla, repositorio y estado.
            await tester.pumpWidget(const SizedBox.shrink());
            activeContainer = ProviderContainer();
            addTearDown(activeContainer.dispose);
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: activeContainer,
                child: const MaterialApp(home: CheckoutScreen()),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text(r'$7.00'), findsOneWidget);
            final Finder recover = find.widgetWithText(
              FilledButton,
              'Recuperar pedido',
            );
            expect(recover.hitTestable(), findsOneWidget);
            await tester.tap(recover);
            await tester.pumpAndSettle();
            expect(submissions, 1);
            if (status == -1) {
              expect(find.byType(OrderSentScreen), findsNothing);
              await tester.runAsync(() async {
                expect(await PendingOrderStorage().load(9), isNull);
                await activeContainer
                    .read(cartProvider.notifier)
                    .add(
                      const Product(
                        id: 4,
                        name: 'Otro plato',
                        price: '5.50',
                        isAvailable: true,
                        sortOrder: 0,
                      ),
                      restaurantId: 7,
                      restaurantName: 'Restaurante',
                    );
              });
              await tester.pumpAndSettle();
              await tester.scrollUntilVisible(
                find.byTooltip('Quitar una unidad de Sub de pollo'),
                -200,
                scrollable: find.byType(Scrollable).first,
              );
              await tester.tap(
                find.byTooltip('Quitar una unidad de Sub de pollo'),
              );
              await tester.pumpAndSettle();
              expect(activeContainer.read(cartProvider).quantityOf(3), 0);
              final Finder confirmAgain = find.widgetWithText(
                FilledButton,
                'Hacer pedido',
              );
              expect(confirmAgain.hitTestable(), findsOneWidget);
              await tester.tap(confirmAgain);
              await tester.pumpAndSettle();
              expect(submissions, 2);
            }
          } else {
            expect(submissions, 1);
          }

          expect(find.byType(OrderSentScreen), findsOneWidget);
          expect(
            tester
                .widget<OrderSentScreen>(find.byType(OrderSentScreen))
                .alreadySent,
            status == 500 || status == 0,
          );
          expect(find.text(r'$8.25'), findsOneWidget);
          expect(find.text('Pedido #42'), findsOneWidget);
          expect(find.text('Restaurante confirmado'), findsOneWidget);
          if (status == 500) {
            expect(activeContainer.read(cartProvider).quantityOf(3), 2);
          } else {
            expect(activeContainer.read(cartProvider).isEmpty, isTrue);
          }
          await tester.runAsync(() async {
            expect(await PendingOrderStorage().load(9), isNull);
          });
          expect(tester.takeException(), isNull);
        }, () => client);
      },
    );
  }
}
