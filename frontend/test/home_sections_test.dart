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
import 'package:torogo/features/cliente/home/home_repository.dart';
import 'package:torogo/features/cliente/home/home_screen.dart';
import 'package:torogo/features/cliente/home/offers_screen.dart';
import 'package:torogo/features/cliente/home/widgets/home_banner.dart';
import 'package:torogo/features/cliente/home/widgets/home_sections.dart';
import 'package:torogo/features/cliente/home/widgets/local_section.dart';
import 'package:torogo/features/cliente/home/widgets/offer_card.dart';
import 'package:torogo/features/cliente/home/widgets/restaurant_card.dart';
import 'package:torogo/features/cliente/pedido/checkout_screen.dart';
import 'package:torogo/features/shared/brand_widgets.dart';
import 'package:torogo/models/food_category.dart';
import 'package:torogo/models/product.dart';
import 'package:torogo/models/restaurant.dart';

Map<String, dynamic> _place(
  int id,
  String name, {
  bool open = true,
  bool local = false,
}) => {
  'is_local': local,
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
  late List<Map<String, dynamic>> offers;
  Map<String, dynamic>? banner;
  late Set<int> locals;
  Completer<void>? slowMenu;
  late ProviderContainer container;

  setUp(() {
    active = [];
    delivered = [];
    ordersFail = false;
    localOpen = true;
    offers = [];
    banner = null;
    locals = {};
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
        'offers': offers,
        'banner': banner,
        'restaurants': [
          _place(1, 'Local 1', local: locals.contains(1)),
          _place(2, 'Local 2', local: locals.contains(2)),
          _place(3, 'Local 3', open: false, local: locals.contains(3)),
        ],
      });
    }
    return json({'message': 'x'}, 404);
  });

  Map<String, dynamic> offer(
    int id,
    int restaurant,
    String price, {
    Duration left = const Duration(days: 3),
  }) => {
    'restaurant_id': restaurant,
    'product': {
      'id': id,
      'name': 'Oferta $id',
      'price': price,
      'regular_price': '3.00',
      'sale_price': price,
      'offer_enabled': true,
      'offer_ends_at': DateTime.now().add(left).toUtc().toIso8601String(),
      'is_available': true,
      'sort_order': 0,
    },
  };

  test('La oferta dice hasta cuándo vale', () {
    final now = DateTime(2026, 12, 27, 15);
    expect(offerEnds(DateTime(2026, 12, 27, 21), now), 'Hasta 9:00 PM');
    expect(offerEnds(DateTime(2026, 12, 28), now), 'Hasta 12:00 AM');
    expect(offerEnds(DateTime(2026, 12, 30, 10), now), 'Hasta 30/12');
    expect(offerEnds(DateTime(2026, 12, 31), now), 'Hasta 30/12');
  });

  for (final (width, scale) in [(320.0, 1.3), (320.0, 2.0), (390.0, 2.0)]) {
    testWidgets('Con letra x$scale en $width la hora no tapa el descuento', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final now = DateTime.now();
      final local = Restaurant.fromJson(_place(1, 'Local 1'));
      final json = offer(21, 1, '2.00')['product'] as Map<String, dynamic>;
      json['offer_ends_at'] = DateTime(
        now.year,
        now.month,
        now.day + 1,
      ).toUtc().toIso8601String();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: OffersScreen(
              data: HomeData(
                zone: null,
                restaurants: [local],
                offers: [(restaurant: local, product: Product.fromJson(json))],
              ),
              onOpen: (_) {},
              onLogin: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('Hasta 12:00 AM')).top,
        greaterThan(tester.getRect(find.text('-33%')).bottom + 8),
      );
      expect(tester.takeException(), isNull);
    });
  }

  test('Un local pone tres ofertas en el Inicio como mucho', () {
    HomeOffer from(int id, int restaurant) => (
      restaurant: Restaurant.fromJson(_place(restaurant, 'Local')),
      product: Product.fromJson(
        offer(id, restaurant, '2.00')['product'] as Map<String, dynamic>,
      ),
    );
    final shown = homeOffers([
      for (var id = 1; id <= 12; id++) from(id, 1),
      from(20, 2),
    ]);
    expect(shown.map((o) => o.product.id), [1, 2, 3, 20]);
  });

  testWidgets('El banner abre su local, y sin banner no queda hueco', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      await open(tester, signedIn: false);
      expect(find.byType(HomeBannerCard), findsNothing);
      await close(tester);

      banner = {
        'restaurant_id': 1,
        'title': 'Hoy pupusas a 2x1 en todos los combos de la casa hasta las 8',
        'image_url': 'http://localhost/web/banner',
      };
      await open(tester, signedIn: false, textScale: 2);
      expect(tester.takeException(), isNull, reason: 'con letra grande crece');
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.text(banner!['title'] as String)),
        isSemantics(
          label: '${banner!['title']}\nLocal 1',
          isButton: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
      await tester.enterText(find.byType(TextField).first, 'Local');
      await tester.pumpAndSettle();
      expect(find.byType(HomeBannerCard), findsNothing);
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(HomeBannerCard));
      await tester.pumpAndSettle();
      expect(asked.any((url) => url.contains('/restaurants/1?')), isTrue);
      expect(tester.takeException(), isNull);
      await close(tester);

      // De un local que no vino en la lista no se muestra.
      banner!['restaurant_id'] = 99;
      await open(tester, signedIn: false);
      expect(find.byType(HomeBannerCard), findsNothing);
      await close(tester);
    }, () => client);
  });

  testWidgets('«Ofertas de hoy» sale solo si hay, y sin las que vencieron', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      await open(tester, signedIn: false);
      expect(find.text('Ofertas de hoy'), findsNothing);
      await close(tester);

      // La del servidor viene por descuento; el Local 1 es el más cercano.
      offers = [
        offer(21, 2, '2.00'),
        offer(22, 1, '2.70'),
        offer(23, 1, '1.00', left: const Duration(minutes: -1)),
      ];
      await open(tester, signedIn: false, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('-33%'), findsOneWidget);
      expect(find.text('-10%'), findsOneWidget);
      expect(find.text('Oferta 23'), findsNothing);

      // Con un filtro puesto se ve solo lo filtrado.
      await tester.tap(find.text('Pupusas').first);
      await tester.pumpAndSettle();
      expect(find.text('Ofertas de hoy'), findsNothing);
      await tester.tap(find.text('Todas'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ver todas').last);
      await tester.pumpAndSettle();
      double x(int id) =>
          tester.getTopLeft(find.byKey(ValueKey('offer-$id'))).dx;
      expect(x(21), lessThan(x(22)));
      await tester.tap(find.text('Más cerca'));
      await tester.pumpAndSettle();
      expect(x(22), lessThan(x(21)));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('offer-22')));
      await tester.pumpAndSettle();
      expect(asked.last, contains('/restaurants/1'));
      await close(tester);
    }, () => client);
  });

  testWidgets('«Sabor de mi pueblo» muestra los de aquí y «Ver todos» filtra', (
    tester,
  ) async {
    final client = server();
    await http.runWithClient(() async {
      // Sin ninguno abierto, la sección no sale.
      locals = {3};
      await open(tester, signedIn: false);
      expect(find.byType(LocalSection), findsNothing);
      await close(tester);

      locals = {1, 3};
      await open(tester, signedIn: false, textScale: 2);
      Finder inside(String text) => find.descendant(
        of: find.byType(LocalSection),
        matching: find.text(text),
      );
      expect(inside('Local 1'), findsOneWidget);
      expect(inside('Local 2'), findsNothing);
      expect(inside('Local 3'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Ver todos'));
      await tester.pumpAndSettle();
      expect(find.text('Local 1'), findsOneWidget);
      expect(find.text('Local 2'), findsNothing);
      expect(find.text('Cerrados ahora'), findsOneWidget);
      expect(find.text('Local 3'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterPill, 'Pizza'));
      await tester.pumpAndSettle();
      expect(find.text('Local 1'), findsNothing);
      await tester.tap(find.widgetWithText(FilterPill, 'Todos'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Local 1'));
      await tester.pumpAndSettle();
      expect(asked.last, contains('/restaurants/1'));
      await close(tester);
    }, () => client);
  });

  testWidgets('Al cambiar la lista, nadie se queda con la foto de otro', (
    tester,
  ) async {
    Restaurant withPhotos(int id) => Restaurant.fromJson({
      ..._place(id, 'Local $id'),
      'cover_url': 'https://example.test/$id-portada.jpg',
      'logo_url': 'https://example.test/$id-logo.jpg',
    });
    Future<List<State>> images(Widget child) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      );
      return tester.stateList(find.byType(Image)).toList();
    }

    // El navegador reusa la imagen vieja si Flutter reusa su estado.
    Widget row(int id) => RestaurantCard(restaurant: withPhotos(id));
    final cover = (await images(row(1))).single;
    expect((await images(row(2))).single, isNot(same(cover)));

    Widget section(List<int> ids) => LocalSection(
      restaurants: [for (final id in ids) withPhotos(id)],
      side: EdgeInsets.zero,
      onOpen: (_) {},
      onAll: () {},
    );
    final before = await images(section([1, 2]));
    expect(before, hasLength(4));
    expect(await images(section([2])), before.sublist(2));

    // Las imágenes sin cargar dejan un temporizador: se cierra acá.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 1));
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
