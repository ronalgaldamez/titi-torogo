import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/location.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/core/widgets/torogo_map.dart';
import 'package:torogo/core/widgets/web_layout.dart';
import 'package:torogo/features/cliente/carrito/cart_panel.dart';
import 'package:torogo/features/cliente/home/home_screen.dart';
import 'package:torogo/features/cliente/home/place_picker_screen.dart';
import 'package:torogo/features/cliente/home/widgets/iphone_hint.dart';

import 'map_tile.dart';

const _restaurant = {
  'id': 1,
  'name': 'Los Tres Cerditos',
  'food_categories': <dynamic>[],
  'address': 'Centro',
  'latitude': 14.1,
  'longitude': -89.1,
  'is_open': true,
  'is_busy': false,
  'estimated_delivery_minutes': 30,
  'delivery_fee': '2.00',
  'distance_km': 0.9,
};

const _gpsPoint = {
  'latitude': 14.11,
  'longitude': -89.16,
  'accuracy': 20.0,
  'timestamp': 0,
};

/// Con permiso dado, pero la ubicación llega cuando se completa [position].
Future<Object?>? Function(MethodCall) _slowGps(Completer<Object?> position) =>
    (call) => switch (call.method) {
      'isLocationServiceEnabled' => Future.value(true),
      'checkPermission' => Future.value(3),
      _ => position.future,
    };

http.Response _zone() => http.Response(
  jsonEncode({
    'zone': {
      'id': 1,
      'name': 'Zona de prueba',
      'delivery_fee': '2.00',
      'courier_fee': '1.50',
      'platform_fee': '0.50',
    },
    'food_categories': <dynamic>[],
    'restaurants': [_restaurant],
  }),
  200,
);

void main() {
  testWidgets('Si mueve el mapa mientras busca el GPS, el pin no se corre', (
    tester,
  ) async {
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger = tester.binding.defaultBinaryMessenger;
    final position = Completer<Object?>();
    messenger.setMockMethodCallHandler(gps, _slowGps(position));
    addTearDown(() => messenger.setMockMethodCallHandler(gps, null));
    final client = MockClient((_) async => mapTile());
    addTearDown(client.close);
    await http.runWithClient(() async {
      Place? used;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => used = await PlacePickerScreen.open(
                context,
                LocationService.fallback,
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ir a mi ubicación'));
      await tester.pump();
      await tester.drag(find.byType(TorogoMap), const Offset(80, 0));
      await tester.pump();
      position.complete(_gpsPoint);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usar este punto'));
      await tester.pumpAndSettle();
      expect(used!.latitude, closeTo(LocationService.fallback.latitude, .001));
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('El lugar marcado gana al GPS tardío y sigue ahí al entrar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger = tester.binding.defaultBinaryMessenger;
    final late = Completer<Object?>();
    messenger.setMockMethodCallHandler(gps, _slowGps(late));
    addTearDown(() => messenger.setMockMethodCallHandler(gps, null));
    final asked = <String?>[];
    final client = MockClient((request) async {
      if (request.url.host == 'tile.openstreetmap.org') return mapTile();
      asked.add(request.url.queryParameters['latitude']);
      return _zone();
    });
    addTearDown(client.close);
    await http.runWithClient(() async {
      Widget app(String session) => ProviderScope(
        overrides: [
          homeVisitProvider.overrideWith(
            (ref) => HomeVisit()..link = {'mapa': '1'},
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: HomeScreen(key: ValueKey(session)),
        ),
      );
      await tester.pumpWidget(app('sin cuenta'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      // Nadie eligió el Mall del Sol: no se puede usar sin mover el mapa.
      expect(find.text('Usar este punto'), findsNothing);
      await tester.tap(find.text('Primero mové el mapa'));
      await tester.pump(const Duration(seconds: 1));
      // Acercarse con la rueda corre el centro, pero no es elegir.
      final mouse = TestPointer(9, PointerDeviceKind.mouse);
      mouse.hover(
        tester.getTopLeft(find.byType(TorogoMap)) + const Offset(60, 60),
      );
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Usar este punto'), findsNothing);
      await tester.drag(find.byType(TorogoMap), const Offset(80, 0));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Usar este punto'));
      await tester.pumpAndSettle();
      late.complete(_gpsPoint);
      await tester.pumpAndSettle();
      expect(asked, isNot(contains('14.11')));
      expect(find.text('Los Tres Cerditos'), findsWidgets);
      expect(find.textContaining('No sabemos dónde estás'), findsNothing);

      // Entrar a la cuenta arma el Inicio de nuevo.
      await tester.pumpWidget(app('con cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Usar este punto'), findsNothing);
      expect(find.textContaining('No sabemos dónde estás'), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets(
    'En compu, sin cuenta: barra arriba, marcar el lugar y carrito al lado del menú',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      const gps = MethodChannel('flutter.baseflow.com/geolocator');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(gps, (_) async => false);
      addTearDown(() => messenger.setMockMethodCallHandler(gps, null));
      var loads = 0;
      var logins = 0;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/restaurants')) {
          loads++;
          return http.Response(
            jsonEncode({
              'zone': {
                'id': 1,
                'name': 'Zona de prueba',
                'delivery_fee': '2.00',
                'courier_fee': '1.50',
                'platform_fee': '0.50',
              },
              'food_categories': <dynamic>[],
              'restaurants': [_restaurant],
            }),
            200,
          );
        }
        if (!request.url.path.endsWith('/restaurants/1')) {
          return http.Response('', 404);
        }
        return http.Response(
          jsonEncode({
            'restaurant': _restaurant,
            'categories': [
              {
                'id': 1,
                'name': 'Pizzas',
                'sort_order': 1,
                'products': [
                  {
                    'id': 1,
                    'name': 'Pizza personal',
                    'price': '4.50',
                    'regular_price': '4.50',
                    'is_available': true,
                    'sort_order': 0,
                  },
                ],
              },
            ],
          }),
          200,
        );
      });
      addTearDown(client.close);
      await http.runWithClient(() async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light(),
              home: HomeScreen(onLogin: () => logins++),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(WebBar), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
        expect(logins, 1);

        await tester.tap(find.text('Cambiar lugar'));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(TorogoMap), const Offset(80, 0));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Usar este punto'));
        await tester.pumpAndSettle();
        expect(loads, 2);
        expect(find.textContaining('No sabemos dónde estás'), findsNothing);

        await tester.tap(find.text('Los Tres Cerditos').last);
        await tester.pumpAndSettle();
        expect(find.byType(CartPanel), findsOneWidget);
        expect(find.text('Elegí un plato y aparece aquí.'), findsOneWidget);
        await tester.tap(find.byTooltip('Ver Pizza personal y agregar'));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Agregar al carrito'));
        await tester.pumpAndSettle();
        expect(find.text(r'$6.50'), findsOneWidget);

        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Entrar para pedir'));
        await tester.pumpAndSettle();
        expect(logins, 2);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets(
    'Si la compu no dice dónde está, no se queda cargando; si contesta tarde, se usa',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      const gps = MethodChannel('flutter.baseflow.com/geolocator');
      final messenger = tester.binding.defaultBinaryMessenger;
      final position = Completer<Object?>();
      messenger.setMockMethodCallHandler(gps, _slowGps(position));
      addTearDown(() => messenger.setMockMethodCallHandler(gps, null));
      final asked = <String?>[];
      final near = Completer<http.Response>();
      final client = MockClient((request) async {
        asked.add(request.url.queryParameters['latitude']);
        return asked.length == 1 ? _zone() : near.future;
      });
      addTearDown(client.close);
      await http.runWithClient(() async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.pump();
        await tester.pump();
        expect(find.text('Los Tres Cerditos'), findsWidgets);
        expect(find.text('Marcar en el mapa'), findsOneWidget);
        expect(find.textContaining('No sabemos dónde estás'), findsOneWidget);

        position.complete(_gpsPoint);
        await tester.pump();
        await tester.pump();
        expect(asked, ['14.101203787387021', '14.11']);
        // Mientras carga la nueva, la lista no desaparece.
        expect(find.text('Los Tres Cerditos'), findsWidgets);
        near.complete(_zone());
        await tester.pumpAndSettle();
        expect(find.text('Los Tres Cerditos'), findsWidgets);
        expect(find.text('Marcar en el mapa'), findsNothing);
        expect(tester.takeException(), isNull);
        // Se cierra acá para que no quede nada pendiente al terminar.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }, () => client);
    },
  );

  testWidgets(
    'En compu, fuera de la zona: el mapa muestra por dónde se entrega',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      const gps = MethodChannel('flutter.baseflow.com/geolocator');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(gps, (_) async => false);
      addTearDown(() => messenger.setMockMethodCallHandler(gps, null));
      final client = MockClient(
        (request) async => request.url.host == 'tile.openstreetmap.org'
            ? mapTile()
            : http.Response(
                jsonEncode({'zone': null, 'restaurants': <dynamic>[]}),
                200,
              ),
      );
      addTearDown(client.close);
      await http.runWithClient(() async {
        Future<void> show(Place? place) async {
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey(place),
              overrides: [
                homeVisitProvider.overrideWith(
                  (ref) => HomeVisit()..picked = place,
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.light(),
                home: const HomeScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        // Metapán: caben los dos puntos.
        await show(
          const Place(latitude: 14.33, longitude: -89.45, isReal: true),
        );
        expect(find.text('Todavía no llegamos ahí'), findsOneWidget);
        final map = tester.getRect(find.byType(TorogoMap));
        for (final label in ['Tu punto', 'Aquí sí entregamos']) {
          expect(map.contains(tester.getCenter(find.text(label))), isTrue);
        }

        // Los Ángeles: solo la zona, para que se siga viendo.
        await show(const Place(latitude: 34, longitude: -118, isReal: true));
        expect(find.text('Tu punto'), findsNothing);
        expect(find.text('Aquí sí entregamos'), findsOneWidget);

        await tester.tap(find.text('Marcar en el mapa'));
        await tester.pumpAndSettle();
        // Ya había marcado un punto: abre ahí, para poder moverlo.
        double? opensAt() =>
            tester.widget<TorogoMap>(find.byType(TorogoMap)).center?.latitude;
        expect(opensAt(), 34);
        await tester.tap(find.text('Usar este punto'));
        await tester.pumpAndSettle();

        // Sin marcar nada, solo el GPS en Metapán: abre en la zona.
        messenger.setMockMethodCallHandler(
          gps,
          (call) async => switch (call.method) {
            'isLocationServiceEnabled' => true,
            'checkPermission' => 3,
            _ => {
              'latitude': 14.33,
              'longitude': -89.45,
              'timestamp': 0,
              'accuracy': 10.0,
            },
          },
        );
        await show(null);
        expect(find.text('Estás aquí'), findsOneWidget);
        await tester.tap(find.text('Marcar en el mapa'));
        await tester.pumpAndSettle();
        expect(opensAt(), LocationService.fallback.latitude);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets('En iPhone enseña a dejar la web en el inicio, una sola vez', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    SharedPreferences.setMockInitialValues({});
    Future<void> show() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: IphoneHint(key: UniqueKey())),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show();
    expect(find.textContaining('Agregar a inicio'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar aviso'));
    await show();
    expect(find.textContaining('Agregar a inicio'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  }, skip: !kIsWeb);
}
