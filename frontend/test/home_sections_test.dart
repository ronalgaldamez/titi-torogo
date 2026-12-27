import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/core/widgets/food_category_icon.dart';
import 'package:torogo/features/cliente/carrito/cart_provider.dart';
import 'package:torogo/features/cliente/home/categories_screen.dart';
import 'package:torogo/features/cliente/home/home_screen.dart';
import 'package:torogo/features/cliente/home/widgets/home_sections.dart';
import 'package:torogo/features/cliente/home/widgets/restaurant_card.dart';
import 'package:torogo/features/cliente/pedido/checkout_screen.dart';
import 'package:torogo/models/food_category.dart';

Map<String, dynamic> _place(int id, String name, {bool open = true}) => {
  'id': id,
  'name': name,
  'address': 'Centro',
  'latitude': 14.1,
  'longitude': -89.1,
  'is_open': open,
  'is_busy': false,
  'estimated_delivery_minutes': 20,
  'delivery_fee': '2.00',
  'food_categories': [
    {'id': id == 1 ? 1 : 2, 'name': id == 1 ? 'Pupusas' : 'Pizza'},
  ],
};

Map<String, dynamic> _order(
  int id,
  int restaurant, {
  String status = 'delivered',
  String label = 'Entregado',
  List<(int, String, int)> items = const [(10, 'Pupusa', 2)],
}) => {
  'id': id,
  'status': status,
  'status_label': label,
  'is_active': status != 'delivered',
  'restaurant': _place(restaurant, 'Local $restaurant'),
  'delivery': {'address': 'Casa', 'latitude': 14.1, 'longitude': -89.1},
  'items': [
    for (final (product, name, quantity) in items)
      {
        'id': product,
        'product_id': product,
        'name': name,
        'unit_price': '1.00',
        'quantity': quantity,
        'subtotal': '1.00',
      },
  ],
  'subtotal': '2.00',
  'delivery_fee': '2.00',
  'courier_fee': '1.50',
  'platform_fee': '0.50',
  'total': '4.00',
  'payment_method': 'cash',
};

void main() {
  late List<Map<String, dynamic>> active;
  late List<Map<String, dynamic>> delivered;
  late bool ordersFail;
  late List<String> asked;
  late bool localOpen;
  Completer<void>? slowMenu;
  late ProviderContainer container;

  setUp(() {
    active = [];
    delivered = [];
    ordersFail = false;
    localOpen = true;
    slowMenu = null;
    asked = [];
  });

  Future<void> open(
    WidgetTester tester, {
    bool signedIn = true,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'torogo_token': 'test'});
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(gps, (_) async => false);
    addTearDown(() => messenger.setMockMethodCallHandler(gps, null));
    container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: HomeScreen(
            onLogout: signedIn ? () async {} : null,
            onLogin: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Como al cerrar sesión: el Inicio se va y la app sigue viva. Si algo quedara
  // preguntando solo, la prueba falla por el reloj pendiente.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SizedBox.shrink(),
      ),
    );
    await tester.pumpAndSettle();
  }

  MockClient server() => MockClient((request) async {
    final path = request.url.path;
    asked.add('$path?${request.url.query}');
    http.Response json(Object body, [int status = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), status);
    if (path.endsWith('/orders')) {
      if (ordersFail) return json({'message': 'Sin conexión'}, 503);
      return json({
        'orders': request.url.queryParameters['status'] == 'delivered'
            ? delivered
            : active,
      });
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
    if (path.endsWith('/restaurants/1')) {
      await slowMenu?.future;
      return json({
        'restaurant': _place(1, 'Local 1', open: localOpen),
        'categories': [
          {
            'id': 1,
            'name': 'Platos',
            'restaurant_id': 1,
            'sort_order': 0,
            'products_count': 1,
            'products': [
              {
                'id': 10,
                'name': 'Pupusa',
                'price': '1.25',
                'is_available': true,
                'menu_category_id': 1,
                'restaurant_id': 1,
                'sort_order': 0,
              },
            ],
          },
        ],
      });
    }
    if (path.endsWith('/restaurants')) {
      return json({
        'zone': {
          'id': 1,
          'name': 'Zona',
          'delivery_fee': '2.00',
          'courier_fee': '1.50',
          'platform_fee': '0.50',
        },
        'food_categories': [
          {'id': 1, 'name': 'Pupusas'},
          {'id': 2, 'name': 'Pizza'},
        ],
        'restaurants': [
          _place(1, 'Local 1'),
          _place(2, 'Local 2'),
          _place(3, 'Local 3', open: false),
        ],
      });
    }
    return json({'message': 'x'}, 404);
  });

  testWidgets('La tira sigue al pedido en curso y se va cuando termina', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      active = [_order(7, 1, status: 'picked_up', label: 'En camino')];
      await open(tester);
      expect(
        find.textContaining(
          'Va hacia tu dirección · Local 1',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.byType(ReorderCard), findsNothing);

      // Se entrega: a los 30 segundos la tira se va sola y ya se puede repetir.
      active = [];
      delivered = [_order(7, 1)];
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.byType(ActiveOrderStrip), findsNothing);
      expect(find.byType(ReorderCard), findsOneWidget);

      // Sin pedidos en curso no se sigue preguntando.
      final before = asked.length;
      await tester.pump(const Duration(minutes: 3));
      expect(asked.length, before);
      await close(tester);
    }, () => client);
  });

  testWidgets('Sin cuenta o si los pedidos fallan, el Inicio carga igual', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      active = [_order(7, 1, status: 'ready', label: 'Listo')];
      await open(tester, signedIn: false);
      expect(find.byType(ActiveOrderStrip), findsNothing);
      expect(asked.where((url) => url.contains('/orders')), isEmpty);
      await close(tester);

      ordersFail = true;
      await open(tester);
      expect(find.byType(RestaurantCard), findsNWidgets(3));
      expect(find.byType(ActiveOrderStrip), findsNothing);
      expect(tester.takeException(), isNull);
      await close(tester);
    }, () => client);
  });

  testWidgets(
    'Pedir de nuevo usa el precio de hoy, avisa lo que falta y pregunta antes de pisar el carrito',
    (tester) async {
      final client = server();
      await http.runWithClient(() async {
        delivered = [
          _order(9, 1, items: [(10, 'Pupusa', 2), (99, 'Yuca', 1)]),
          _order(8, 1),
          _order(6, 3),
        ];
        await open(tester);
        // Uno por restaurante, y el cerrado no se ofrece.
        expect(find.byType(ReorderCard), findsOneWidget);
        await tester.tap(find.byType(ReorderCard));
        await tester.pumpAndSettle();
        expect(find.byType(CheckoutScreen), findsOneWidget);
        expect(
          find.text('Un plato de ese pedido no está disponible hoy.'),
          findsOneWidget,
        );
        expect(container.read(cartProvider).subtotal, '2.50');

        Navigator.of(tester.element(find.byType(CheckoutScreen))).pop();
        await tester.pumpAndSettle();
        await container.read(cartProvider.notifier).decrease(10);
        await tester.pumpAndSettle();
        await tester.tap(find.byType(ReorderCard));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(container.read(cartProvider).totalUnits, 1);
        expect(find.byType(CheckoutScreen), findsNothing);

        await tester.tap(find.byType(ReorderCard));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vaciar y agregar'));
        await tester.pumpAndSettle();
        expect(find.byType(CheckoutScreen), findsOneWidget);
        expect(container.read(cartProvider).totalUnits, 2);
        Navigator.of(tester.element(find.byType(CheckoutScreen))).pop();
        await tester.pumpAndSettle();
        await container.read(cartProvider.notifier).decrease(10);
        await tester.pumpAndSettle();

        localOpen = false;
        await tester.tap(find.byType(ReorderCard));
        await tester.pumpAndSettle();
        expect(find.text('Local 1 acaba de cerrar.'), findsOneWidget);
        expect(container.read(cartProvider).totalUnits, 1);
        await close(tester);
      }, () => client);
    },
  );

  testWidgets('Pedir de nuevo no salta encima de otra pantalla', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      delivered = [_order(8, 1)];
      await open(tester);
      slowMenu = Completer<void>();
      await tester.tap(find.byType(ReorderCard));
      await tester.pump();
      await tester.tap(find.text('Ver todas'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      slowMenu!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CategoriesScreen), findsOneWidget);
      expect(find.byType(CheckoutScreen), findsNothing);
      expect(container.read(cartProvider).isEmpty, isTrue);
      await close(tester);
    }, () => client);
  });

  testWidgets('Con el local cerrado el carrito avisa y no deja pedir', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      delivered = [_order(8, 1)];
      await open(tester);
      await tester.tap(find.byType(ReorderCard));
      await tester.pumpAndSettle();
      FilledButton order() => tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Hacer pedido'),
          matching: find.bySubtype<FilledButton>(),
        ),
      );
      expect(order().onPressed, isNotNull);

      Navigator.of(tester.element(find.byType(CheckoutScreen))).pop();
      await tester.pumpAndSettle();
      localOpen = false;
      await tester.tap(find.text('Ver pedido'));
      await tester.pumpAndSettle();
      expect(order().onPressed, isNull);
      expect(
        find.textContaining('Local 1 está cerrado en este momento.'),
        findsOneWidget,
      );
      await close(tester);
    }, () => client);
  });

  testWidgets('Con la pestaña escondida la tira deja de preguntar', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      active = [_order(7, 1, status: 'ready', label: 'Listo para recoger')];
      await open(tester);
      expect(find.textContaining('Tu comida está lista'), findsOneWidget);
      expect(find.textContaining('recoger'), findsNothing);
      int orders() => asked.where((url) => url.contains('/orders')).length;
      final before = orders();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(minutes: 2));
      expect(orders(), before);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(orders(), greaterThan(before));
      await close(tester);
    }, () => client);
  });

  testWidgets(
    'En la web, Quiero vender deja ver el correo aunque no abra nada',
    (tester) async {
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(launcher, (_) async => true);
      addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: HomeFooter())),
        ),
      );
      await tester.tap(find.text('¿Tenés un negocio?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Escribinos a'), findsOneWidget);
    },
    skip: !kIsWeb,
  );

  testWidgets('Ver todas cuenta los locales y filtra al tocar una', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      await open(tester);
      expect(find.byType(HomeFooter), findsOneWidget);
      await tester.tap(find.text('Ver todas'));
      await tester.pumpAndSettle();
      expect(find.text('2 locales'), findsOneWidget);
      expect(find.text('1 local'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(CategoriesScreen),
          matching: find.text('Pupusas'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RestaurantCard), findsOneWidget);
      expect(find.byType(HomeFooter), findsNothing);
      await close(tester);
    }, () => client);
  });

  testWidgets('Con letra grande no se corta nada', (tester) async {
    final client = server();
    await http.runWithClient(() async {
      active = [_order(7, 1, status: 'ready', label: 'Listo para recoger')];
      delivered = [_order(9, 1)];
      await open(tester, textScale: 2);
      await tester.drag(find.byType(ListView).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(find.byType(HomeFooter), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    }, () => client);
  });

  testWidgets('Cada comida conocida tiene su dibujo y se puede pintar', (
    tester,
  ) async {
    const names = [
      'Pupusas', 'Hamburguesas', 'Pollo', 'Tacos', 'Comida típica', 'Pizza',
      'Café', 'Postres', 'Mariscos', 'Bebidas', 'Desayunos', 'Comida china',
      'Saludable', //
    ];
    for (final name in names) {
      expect(foodDrawingFor(name), isNotNull, reason: name);
    }
    // Pintarlos de verdad: un dato mal escrito en un dibujo revienta aquí.
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(
          children: [
            for (final name in names)
              FoodCategoryIcon(category: FoodCategory(id: 1, name: name)),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(foodDrawingFor('Comida tipica'), foodDrawingFor('Comida típica'));
    expect(foodDrawingFor('Cuca'), isNull);
  });
}
