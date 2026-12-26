import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/push.dart';
import 'package:torogo/features/cliente/pedido/order_tracking_screen.dart';
import 'package:torogo/features/restaurante/restaurante_shell.dart';
import 'package:torogo/main.dart';

void main() {
  Future<void> openApp(WidgetTester tester, String? role) async {
    SharedPreferences.setMockInitialValues({
      if (role != null) ...{'torogo_token': 't', 'torogo_role': role},
    });
    await tester.pumpWidget(const ProviderScope(child: ToroGoApp()));
    await tester.pump();
    await tester.pump();
  }

  // Sin red: aca solo importa que pantalla se abre.
  Future<void> offline(Future<void> Function() body) => http.runWithClient(
    body,
    () => MockClient((_) async => http.Response('{}', 503)),
  );

  testWidgets('El aviso le abre su pedido al cliente una sola vez', (
    tester,
  ) async {
    await offline(() async {
      await openApp(tester, 'client');
      Push.instance.onOpened!(35);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      Push.instance.onOpened!(35);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      final screens = find.byType(OrderTrackingScreen, skipOffstage: false);
      expect(screens, findsOneWidget);
      expect(tester.widget<OrderTrackingScreen>(screens).orderId, 35);

      // Con ese chat en pantalla, tocar el aviso no abre nada encima.
      Push.instance.openChat = 36;
      Push.instance.onOpened!(36);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(screens, findsOneWidget);
      Push.instance.openChat = null;

      Push.instance.onOpened!(36);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(screens, findsNWidgets(2));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  testWidgets(
    'El aviso lleva al restaurante a Pedidos sin cerrar lo de encima',
    (tester) async {
      await offline(() async {
        await openApp(tester, 'restaurant');
        int tab() => tester
            .widget<NavigationBar>(
              find.byType(NavigationBar, skipOffstage: false),
            )
            .selectedIndex;
        await tester.tap(find.text('Mi menú'));
        await tester.pump();
        expect(tab(), 1);

        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Plato a medias')),
              ),
            );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        Push.instance.onOpened!(35);
        await tester.pump();

        expect(find.text('Plato a medias'), findsOneWidget);
        expect(
          find.byType(RestauranteShell, skipOffstage: false),
          findsOneWidget,
        );
        expect(tab(), 0);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    },
  );

  test('Con la app abierta se muestra lo que no suena por otro lado', () {
    bool shows(bool whenOpen, String tag, {required bool live}) =>
        Push.instance.showsWhenOpen(whenOpen: whenOpen, tag: tag, live: live);

    expect(shows(false, 'pedido-7', live: true), isFalse);
    expect(shows(false, 'pedido-7', live: false), isTrue);
    expect(shows(true, 'pedido-7', live: true), isTrue);

    Push.instance.openChat = 7;
    expect(shows(true, 'mensaje-7', live: false), isFalse);
    expect(shows(true, 'mensaje-8', live: true), isTrue);
    Push.instance.openChat = null;
  });

  testWidgets('Sin sesión el aviso no abre nada', (tester) async {
    await offline(() async {
      await openApp(tester, null);
      Push.instance.onOpened!(35);
      await tester.pump();
      expect(
        find.byType(OrderTrackingScreen, skipOffstage: false),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
