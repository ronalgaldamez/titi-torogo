import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:torogo/core/location.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/core/widgets/torogo_map.dart';
import 'package:torogo/features/cliente/direcciones/address_form_screen.dart';
import 'package:torogo/features/cliente/home/place_picker_screen.dart';

import 'map_tile.dart';

const _updates = EventChannel('flutter.baseflow.com/geolocator_updates');

Map<String, dynamic> _reading(
  double latitude,
  double accuracy, {
  Duration age = Duration.zero,
}) => {
  'latitude': latitude,
  'longitude': -89.15,
  'accuracy': accuracy,
  'timestamp': DateTime.now().subtract(age).millisecondsSinceEpoch,
};

void main() {
  late MockStreamHandlerEventSink gps;
  late bool listening;
  late List<Object?> asked;

  void mockGps(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    asked = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getCurrentPosition') {
        asked.add(call.arguments);
        return _reading(14.101, 70);
      }
      return call.method == 'checkPermission' ? 3 : true;
    });
    messenger.setMockStreamHandler(
      _updates,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          gps = sink;
          listening = true;
        },
        onCancel: (_) => listening = false,
      ),
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockStreamHandler(_updates, null);
    });
  }

  Future<void> open(WidgetTester tester, void Function(Place?) used) async {
    mockGps(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => used(
              await PlacePickerScreen.open(context, LocationService.fallback),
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
    await tester.pump();
  }

  Future<void> send(WidgetTester tester, Map<String, dynamic> reading) async {
    gps.success(reading);
    await tester.pump();
    await tester.pump();
  }

  Future<void> withTiles(Future<void> Function() body) {
    final client = MockClient((_) async => mapTile());
    addTearDown(client.close);
    return http.runWithClient(body, () => client);
  }

  testWidgets('Se queda con la lectura más exacta, no con la primera', (
    tester,
  ) async {
    await withTiles(() async {
      Place? used;
      await open(tester, (place) => used = place);
      // Un punto guardado de otro lugar no cuenta, aunque diga ser exacto.
      await send(tester, _reading(14.5, 3, age: const Duration(minutes: 5)));
      expect(find.text('Buscando tu punto exacto…'), findsOneWidget);
      await send(tester, _reading(14.101, 60));
      expect(find.textContaining('±60 m'), findsOneWidget);
      gps.error(code: 'POSITION_UNAVAILABLE');
      await tester.pump();
      await send(tester, _reading(14.102, 8));
      await tester.pumpAndSettle();
      expect(listening, isFalse, reason: 'con 8 m ya no gasta batería');
      expect(
        find.text('Mové el mapa hasta que el pin quede en tu puerta.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Usar este punto'));
      await tester.pumpAndSettle();
      expect(used!.latitude, closeTo(14.102, .00001));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Con la hora del teléfono adelantada el GPS igual sirve', (
    tester,
  ) async {
    await withTiles(() async {
      await open(tester, (_) {});
      const late = Duration(minutes: 2);
      await send(tester, _reading(14.5, 3, age: late));
      await send(tester, _reading(14.101, 8, age: late));
      await tester.pumpAndSettle();
      final map = tester.widget<TorogoMap>(find.byType(TorogoMap)).controller!;
      expect(map.camera.center.latitude, closeTo(14.101, .00001));
      expect(asked, isEmpty);
    });
  });

  testWidgets('Después de mover el mapa puede volver a su ubicación ya', (
    tester,
  ) async {
    await withTiles(() async {
      await open(tester, (_) {});
      await send(tester, _reading(14.101, 60));
      await tester.drag(find.byType(TorogoMap), const Offset(80, 0));
      await tester.pump(const Duration(seconds: 5));
      await tester.tap(find.byTooltip('Ir a mi ubicación'));
      await tester.pump();
      await tester.pump();
      await send(tester, _reading(14.102, 50));
      // La primera búsqueda se vence, y no apaga la segunda.
      await tester.pump(const Duration(seconds: 8));
      expect(find.textContaining('Buscando'), findsOneWidget);
      await send(tester, _reading(14.103, 8));
      await tester.pumpAndSettle();
      final map = tester.widget<TorogoMap>(find.byType(TorogoMap)).controller!;
      expect(map.camera.center.latitude, closeTo(14.103, .00001));
      expect(listening, isFalse);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Bajo techo usa la mejor que llegó y avisa cuánto puede fallar', (
    tester,
  ) async {
    await withTiles(() async {
      Place? used;
      await open(tester, (place) => used = place);
      await send(tester, _reading(14.101, 35));
      await send(tester, _reading(14.109, 80));
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
      expect(listening, isFalse);
      expect(find.textContaining('puede fallar unos 35 m'), findsOneWidget);
      await tester.tap(find.text('Usar este punto'));
      await tester.pumpAndSettle();
      expect(used!.latitude, closeTo(14.101, .00001));
    });
  });

  testWidgets('Sin lecturas pide una sola vez más, no repite los satélites', (
    tester,
  ) async {
    await withTiles(() async {
      await open(tester, (_) {});
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      expect(asked, hasLength(1));
      expect(find.textContaining('puede fallar unos 70 m'), findsOneWidget);
    });
  });

  testWidgets('Una lectura mejor no le quita el zoom a la persona', (
    tester,
  ) async {
    await withTiles(() async {
      await open(tester, (_) {});
      await send(tester, _reading(14.101, 60));
      final map = tester.widget<TorogoMap>(find.byType(TorogoMap)).controller!;
      expect(map.camera.zoom, 18);
      final middle = tester.getCenter(find.byType(TorogoMap));
      final left = await tester.startGesture(
        middle - const Offset(100, 0),
        pointer: 11,
      );
      final right = await tester.startGesture(
        middle + const Offset(100, 0),
        pointer: 12,
      );
      for (var i = 0; i < 6; i++) {
        await left.moveBy(const Offset(12, 0));
        await right.moveBy(const Offset(-12, 0));
        await tester.pump();
      }
      await left.up();
      await right.up();
      await tester.pump();
      final zoom = map.camera.zoom;
      expect(zoom, lessThan(17.5));
      await send(tester, _reading(14.102, 30));
      expect(map.camera.zoom, zoom);
      expect(map.camera.center.latitude, closeTo(14.102, .00001));
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      expect(map.camera.zoom, zoom);
    });
  });

  testWidgets('En una computadora no dice kilómetros en metros', (
    tester,
  ) async {
    await withTiles(() async {
      await open(tester, (_) {});
      await send(tester, _reading(14.101, 25000));
      expect(find.textContaining('25000'), findsNothing);
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tu ubicación es aproximada'), findsOneWidget);
      expect(find.text('Primero mové el mapa'), findsOneWidget);
    });
  });

  testWidgets('Al guardar una dirección avisa si el punto puede fallar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (meters, warns) in [(80.0, true), (8.0, false)]) {
      await withTiles(() async {
        mockGps(tester);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: AddressFormScreen(key: UniqueKey()),
          ),
        );
        await tester.pump();
        await tester.pump();
        await send(tester, _reading(14.101, meters));
        await tester.pump(const Duration(seconds: 12));
        await tester.pumpAndSettle();
        expect(find.text('Ubicación de entrega'), findsOneWidget);
        expect(
          find.textContaining('puede fallar unos 80 m'),
          warns ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  for (final afterReading in [false, true]) {
    testWidgets('Si mueve el pin, el GPS no se lo corre ($afterReading)', (
      tester,
    ) async {
      await withTiles(() async {
        Place? used;
        await open(tester, (place) => used = place);
        if (afterReading) await send(tester, _reading(14.101, 35));
        final start = afterReading ? 14.101 : LocationService.fallback.latitude;
        await tester.drag(find.byType(TorogoMap), const Offset(80, 0));
        await tester.pump();
        expect(find.textContaining('Buscando'), findsNothing);
        await send(tester, _reading(14.2, 5));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Usar este punto'));
        await tester.pumpAndSettle();
        expect(used!.latitude, closeTo(start, .001));
        expect(tester.takeException(), isNull);
      });
    });
  }
}
