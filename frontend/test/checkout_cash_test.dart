import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/location.dart';
import 'package:torogo/core/money.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/features/cliente/carrito/cart_bar.dart';
import 'package:torogo/features/cliente/carrito/cart_provider.dart';
import 'package:torogo/features/cliente/pedido/checkout_screen.dart';
import 'package:torogo/features/cliente/restaurante/restaurant_detail_screen.dart';
import 'package:torogo/features/motorizado/courier_presentation.dart';
import 'package:torogo/models/order.dart';
import 'package:torogo/models/product.dart';

import 'map_tile.dart';

const _sub = Product(
  id: 3,
  name: 'Sub',
  price: '9.00',
  isAvailable: true,
  sortOrder: 0,
);

final _restaurant = {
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

void main() {
  late List<Map<String, dynamic>> sent;
  late ProviderContainer container;
  late int logins;
  late bool offline;
  late List<String?> menuLatitudes;

  http.Client server() => MockClient((request) async {
    http.Response json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    final path = request.url.path;
    if (request.url.host == 'tile.openstreetmap.org') {
      return mapTile();
    }
    if (path.endsWith('/me')) return json({'id': 9});
    if (path.endsWith('/addresses')) {
      return json({
        'addresses': [
          {
            'id': 1,
            'label': 'Casa',
            'address': 'Centro',
            'latitude': 14.1,
            'longitude': -89.1,
            'is_default': true,
            'delivery_version': 'v1',
          },
        ],
      });
    }
    if (path.endsWith('/restaurants/7')) {
      menuLatitudes.add(request.url.queryParameters['latitude']);
      return json({
        'restaurant': _restaurant,
        'categories': [
          {
            'id': 1,
            'name': 'Menú',
            'sort_order': 0,
            'products': [
              {
                'id': 3,
                'name': 'Sub',
                'price': '9.00',
                'is_available': true,
                'sort_order': 0,
              },
            ],
          },
        ],
      });
    }
    if (request.method == 'POST' && path.endsWith('/orders')) {
      sent.add(jsonDecode(request.body) as Map<String, dynamic>);
      if (offline) throw http.ClientException('sin señal');
    }
    if (path.endsWith('/orders/recover')) return json({'order': null});
    return json({'message': 'No se pudo'}, 422);
  });

  /// Abre el carrito como desde el Inicio: sin la carta detrás.
  Future<void> open(
    WidgetTester tester, {
    bool signedIn = true,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(320, 3000);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({if (signedIn) 'torogo_token': 'x'});
    sent = [];
    logins = 0;
    offline = false;
    menuLatitudes = [];
    container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.runAsync(
      () => container
          .read(cartProvider.notifier)
          .add(_sub, restaurantId: 7, restaurantName: 'Local'),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: const Text('Inicio'),
            bottomNavigationBar: CartBar(onLogin: () => logins++),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ver pedido'));
    await tester.pumpAndSettle();
  }

  Finder chip(String label) => find.widgetWithText(ChoiceChip, label);
  bool canOrder(WidgetTester tester) =>
      tester
          .widget<FilledButton>(
            find.ancestor(
              of: find.text('Hacer pedido'),
              matching: find.bySubtype<FilledButton>(),
            ),
          )
          .onPressed !=
      null;

  test('El vuelto no tiene centavos fantasma ni sale negativo', () {
    expect(Money.change('20.00', '11.00'), '9.00');
    expect(Money.change('20.00', '19.90'), '0.10');
    expect(Money.change('11.00', '11.00'), isNull);
    expect(Money.change('5.00', '11.00'), isNull);
    expect(Money.change(null, '11.00'), isNull);
  });

  testWidgets('El billete dice el vuelto, viaja y no se queda corto', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      await open(tester);
      // 9.00 + 2.00 de envío.
      expect(find.text(r'Tené listos $11.00.'), findsOneWidget);
      expect(chip(r'$10'), findsNothing);
      await tester.tap(chip(r'$20'));
      await tester.pumpAndSettle();
      expect(
        find.text(r'El motorista llevará $9.00 de vuelto.'),
        findsOneWidget,
      );

      // Con otro plato el total pasa a 20.00 justos; con otro más, no alcanza.
      final cart = container.read(cartProvider.notifier);
      await cart.add(_sub, restaurantId: 7, restaurantName: 'Local');
      await tester.pumpAndSettle();
      expect(find.text(r'Tené listos $20.00.'), findsOneWidget);
      expect(canOrder(tester), isTrue);
      await cart.add(_sub, restaurantId: 7, restaurantName: 'Local');
      await tester.pumpAndSettle();
      expect(
        find.text(r'Con $20.00 no alcanza para $29.00.'),
        findsNWidgets(2),
      );
      expect(canOrder(tester), isFalse);

      await tester.tap(chip('Otro'));
      await tester.pumpAndSettle();
      expect(canOrder(tester), isFalse);
      await tester.enterText(
        find.byKey(const ValueKey('checkout-cash')),
        '40,5',
      );
      await tester.pumpAndSettle();
      expect(
        find.text(r'El motorista llevará $11.50 de vuelto.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Hacer pedido'));
      await tester.pumpAndSettle();
      expect(sent.single['cash_with'], '40.50');

      await tester.tap(chip('Exacto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hacer pedido'));
      await tester.pumpAndSettle();
      expect(sent.last.containsKey('cash_with'), isFalse);
    }, () => client);
  });

  testWidgets('El vuelto tiene tope y el aviso dice qué está mal', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      await open(tester);
      await tester.tap(chip('Otro'));
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('checkout-cash'));
      const limit = r'El motorista lleva hasta $50.00 de vuelto.';
      const format = 'Escribí el monto en números, como 20 o 20.50.';
      for (final (value, error) in [
        ('61', null), // 11.00 de total: 50.00 justos de vuelto.
        ('61.01', limit),
        ('1000', limit),
        ('20.123', format),
        ('', format),
      ]) {
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
        expect(canOrder(tester), error == null, reason: value);
        if (error != null) {
          expect(find.text(error), findsNWidgets(2), reason: value);
        }
      }
      // Con 49.00 de total, el de 100 pasaría del tope: no se ofrece.
      await tester.tap(chip('Exacto'));
      for (var i = 0; i < 4; i++) {
        await container
            .read(cartProvider.notifier)
            .add(_sub, restaurantId: 7, restaurantName: 'Local');
      }
      await tester.pumpAndSettle();
      expect(chip(r'$50'), findsOneWidget);
      expect(chip(r'$100'), findsNothing);
    }, () => client);
  });

  testWidgets('Tras un corte, recuperar el carrito conserva el billete', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      await open(tester);
      await tester.tap(chip(r'$20'));
      await tester.pumpAndSettle();
      offline = true;
      await tester.tap(find.text('Hacer pedido'));
      await tester.pumpAndSettle();
      expect(sent.single['cash_with'], '20.00');

      // Otra pantalla: solo queda lo guardado en el teléfono.
      Navigator.of(tester.element(find.byType(CheckoutScreen))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver pedido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recuperar pedido'));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(chip(r'$20')).selected, isTrue);
      expect(
        find.text(r'El motorista llevará $9.00 de vuelto.'),
        findsOneWidget,
      );
      expect(canOrder(tester), isTrue);
    }, () => client);
  });

  testWidgets('El pago cabe con la letra al doble', (tester) async {
    final client = server();
    await http.runWithClient(() async {
      await open(tester, textScale: 2);
      await tester.ensureVisible(chip(r'$20'));
      await tester.pumpAndSettle();
      expect(find.text('Efectivo al recibir'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Agregar más platos abre la carta y no deja carritos detrás', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      await open(tester, signedIn: false);
      expect(find.text('Preparación 30 min'), findsOneWidget);
      await tester.tap(find.text('Agregar más platos'));
      await tester.pumpAndSettle();
      expect(find.byType(RestaurantDetailScreen), findsOneWidget);
      // Sin cuenta no hay dirección: va el lugar del Inicio, para ver el envío.
      expect(menuLatitudes.last, '${LocationService.fallback.latitude}');
      expect(find.byType(CheckoutScreen, skipOffstage: false), findsNothing);

      // Y desde ahí, sin cuenta, «Entrar» sigue llevando a entrar.
      await tester.tap(find.text('Ver pedido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entrar para pedir'));
      await tester.pumpAndSettle();
      expect(find.text('Inicio'), findsOneWidget);
      expect(logins, 1);
    }, () => client);
  });

  testWidgets('El motorista ve el vuelto antes de tomar el pedido', (
    tester,
  ) async {
    Order order(String? cash) => Order.fromJson({
      'id': 1,
      'status': 'ready',
      'status_label': 'Listo',
      'is_active': true,
      'restaurant': _restaurant,
      'items': <dynamic>[],
      'subtotal': '9.00',
      'delivery_fee': '2.00',
      'courier_fee': '1.50',
      'platform_fee': '0.50',
      'total': '11.00',
      'payment_method': 'cash',
      'cash_with': cash,
    });
    for (final (cash, shown) in [
      ('20.00', true),
      ('11.00', false),
      (null, false),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: SingleChildScrollView(
              child: CourierAvailableCard(order: order(cash), onTake: () {}),
            ),
          ),
        ),
      );
      expect(
        find.text(r'Paga con $20.00: llevá $9.00 de vuelto'),
        shown ? findsOneWidget : findsNothing,
      );
    }
    await tester.pump(const Duration(milliseconds: 1));
  });
}
