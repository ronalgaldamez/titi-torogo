import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/features/cliente/carrito/cart_provider.dart';
import 'package:torogo/features/cliente/carrito/cart_bar.dart';
import 'package:torogo/features/cliente/checkout_appearance.dart';
import 'package:torogo/features/cliente/pedido/checkout_screen.dart';
import 'package:torogo/models/product.dart';

const _product = Product(
  id: 3,
  name: 'Sub de pollo',
  price: '4.00',
  isAvailable: true,
  sortOrder: 0,
);

/// El carrito pide la carta aunque no haya cuenta; aquí, sin señal.
http.Client _offline() =>
    MockClient((_) async => throw http.ClientException('sin señal'));

void main() {
  test(
    'Agregar desde el menú actualizado conserva unidades y cambia el precio',
    () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final cart = container.read(cartProvider.notifier);
      await cart.add(_product, restaurantId: 7, restaurantName: 'Restaurante');
      await cart.add(
        const Product(
          id: 3,
          name: 'Sub de pollo',
          price: '5.50',
          isAvailable: true,
          sortOrder: 0,
        ),
        restaurantId: 7,
        restaurantName: 'Restaurante',
      );

      final updated = container.read(cartProvider);
      expect(updated.quantityOf(3), 2);
      expect(updated.subtotal, '11.00');
    },
  );

  testWidgets('La barra abre el pedido, cambia cantidades y lo vacía', (
    tester,
  ) async {
    await http.runWithClient(() async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Sin sesión: el carrito tiene que poder verse y editarse igual.
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.runAsync(
        () => container
            .read(cartProvider.notifier)
            .add(_product, restaurantId: 7, restaurantName: 'Restaurante'),
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: Text('Menú'),
              bottomNavigationBar: CartBar(restaurantId: 7),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ver pedido'));
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(find.text('Agregar más platos'), findsOneWidget);
      final add = find.byTooltip('Agregar una unidad de Sub de pollo');
      final remove = find.byTooltip('Quitar una unidad de Sub de pollo');
      for (final control in [add, remove]) {
        expect(tester.getSize(control).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(control).height, greaterThanOrEqualTo(48));
      }
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(container.read(cartProvider).quantityOf(3), 2);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(container.read(cartProvider).quantityOf(3), 1);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Entrar para pedir'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Vaciar carrito'));
      await tester.pumpAndSettle();
      expect(container.read(cartProvider).isEmpty, isTrue);
      expect(find.text('Tu carrito está vacío.'), findsOneWidget);
      expect(find.text('Entrar para pedir'), findsNothing);
      await tester.tap(find.text('Volver al menú'));
      await tester.pumpAndSettle();
      expect(find.text('Menú').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, _offline);
  });

  testWidgets('Desde la carta de otro local dice de quién es el pedido', (
    tester,
  ) async {
    await http.runWithClient(() async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.runAsync(
        () => container
            .read(cartProvider.notifier)
            .add(_product, restaurantId: 7, restaurantName: 'Restaurante'),
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(bottomNavigationBar: CartBar(restaurantId: 8)),
          ),
        ),
      );
      expect(find.text('Pedido de Restaurante'), findsOneWidget);
      await tester.tap(find.text('Ver pedido'));
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutScreen), findsOneWidget);
    }, _offline);
  });

  testWidgets('La miniatura limita ambas dimensiones según la densidad', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(devicePixelRatio: 3),
        child: Center(
          child: CheckoutThumbnail('https://example.test/plato.jpg'),
        ),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as ResizeImage;
    expect(provider.width, 192);
    expect(provider.height, 192);
    expect(provider.policy, ResizeImagePolicy.fit);
  }, skip: kIsWeb); // En la web la foto va a su tamaño original.
}
