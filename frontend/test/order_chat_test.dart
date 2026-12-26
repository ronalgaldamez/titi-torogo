import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/features/shared/chat/order_chat_screen.dart';

Map<String, dynamic> message(int id, String body, {bool mine = false}) => {
  'id': id,
  'body': body,
  'mine': mine,
  'read': false,
  'created_at': '2026-12-25T19:30:00-06:00',
};

Map<String, dynamic> chat(
  List<Map<String, dynamic>> messages, {
  bool open = true,
}) => {
  'other_id': 7,
  'other_name': 'Carlos Mejía',
  'is_open': open,
  'status_label': open ? 'En camino' : 'Entregado',
  'messages': messages,
};

/// Sin pumpAndSettle: el indicador de carga nunca se queda quieto.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> withServer(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handler,
  Future<void> Function() body, {
  bool isCourier = false,
}) async {
  SharedPreferences.setMockInitialValues({'torogo_token': 'token'});
  await http.runWithClient(() async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OrderChatScreen(orderId: 50, isCourier: isCourier),
      ),
    );
    await settle(tester);
    await body();
    // Se cierra la pantalla y se dejan vencer los temporizadores del teclado.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }, () => MockClient(handler));
}

http.Response json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('Si falla el envío, reintentar no duplica el mensaje', (
    tester,
  ) async {
    final keys = <String>[];
    await withServer(
      tester,
      (request) async {
        if (request.method == 'GET') return json(chat([]));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        keys.add(body['idempotency_key'] as String);
        if (keys.length == 1) throw Exception('sin señal');
        return json(chat([message(1, body['body'] as String, mine: true)]));
      },
      () async {
        await tester.enterText(find.byType(TextField), 'Portón verde');
        await tester.tap(find.byTooltip('Enviar'));
        await settle(tester);
        expect(find.textContaining('No se pudo mandar'), findsOneWidget);
        // Lo escrito no se pierde.
        expect(find.text('Portón verde'), findsOneWidget);

        await tester.tap(find.byTooltip('Enviar'));
        await settle(tester);
        expect(keys, hasLength(2));
        expect(keys.toSet(), hasLength(1));
        expect(find.textContaining('Enviado'), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );

        // Mandar lo mismo otra vez, ya confirmado, es un mensaje nuevo.
        await tester.enterText(find.byType(TextField), 'Portón verde');
        await tester.tap(find.byTooltip('Enviar'));
        await settle(tester);
        expect(keys.toSet(), hasLength(2));
      },
    );
  });

  testWidgets('Lo que escribe mientras se manda otro mensaje no se borra', (
    tester,
  ) async {
    final sent = Completer<void>();
    await withServer(
      tester,
      (request) async {
        if (request.method == 'GET') return json(chat([]));
        await sent.future;
        return json(chat([message(1, 'Uno', mine: true)]));
      },
      () async {
        await tester.enterText(find.byType(TextField), 'Uno');
        await tester.tap(find.byTooltip('Enviar'));
        await settle(tester);
        await tester.enterText(find.byType(TextField), 'Dos');
        sent.complete();
        await settle(tester);
        expect(find.text('Uno'), findsOneWidget);
        expect(find.text('Dos'), findsOneWidget);
      },
    );
  });

  testWidgets('El motorista manda un mensaje con un toque', (tester) async {
    String? sent;
    await withServer(
      tester,
      isCourier: true,
      (request) async {
        if (request.method == 'GET') return json(chat([]));
        sent = (jsonDecode(request.body) as Map)['body'] as String;
        return json(chat([message(1, sent!, mine: true)]));
      },
      () async {
        await tester.enterText(find.byType(TextField), 'a medias');
        await tester.tap(find.text('Ya llegué'));
        await settle(tester);
        expect(sent, 'Ya llegué');
        expect(find.text('a medias'), findsOneWidget);
      },
    );
  });

  testWidgets('El teléfono rechazado muestra el motivo', (tester) async {
    await withServer(
      tester,
      (request) async => request.method == 'GET'
          ? json(chat([]))
          : json({
              'message': 'Por tu seguridad, no se pueden mandar números.',
            }, 422),
      () async {
        await tester.enterText(find.byType(TextField), '70123456');
        await tester.tap(find.byTooltip('Enviar'));
        await settle(tester);
        expect(find.textContaining('Por tu seguridad'), findsOneWidget);
      },
    );
  });

  testWidgets('Cerrado se puede leer, pedir soporte y reportar, no escribir', (
    tester,
  ) async {
    Map<String, dynamic>? report;
    await withServer(
      tester,
      (request) async {
        if (request.url.path.endsWith('/report')) {
          report = jsonDecode(request.body) as Map<String, dynamic>;
          return json({'message': 'ok'});
        }
        return json(chat([message(1, 'Ya llegué')], open: false));
      },
      () async {
        expect(find.text('Ya llegué'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.text('Contactar soporte'), findsOneWidget);

        await tester.tap(find.byTooltip('Reportar a Carlos Mejía'));
        await tester.pumpAndSettle();
        expect(find.text('¿Qué pasó con Carlos?'), findsOneWidget);
        await tester.tap(find.text('Enviar reporte'));
        await tester.pump();
        expect(report, isNull, reason: 'Falta elegir un motivo');
        await tester.tap(find.text('Me pidió mi número u otros datos'));
        await tester.pump();
        await tester.tap(find.text('Enviar reporte'));
        await settle(tester);
        expect(report!['reason'], 'personal_data');
        expect(report!['reported_id'], 7);
        await tester.pumpAndSettle();
        expect(find.text('Ya llegué'), findsOneWidget);
      },
    );
  });

  testWidgets('Los mensajes nuevos llegan aunque no haya tiempo real', (
    tester,
  ) async {
    var loads = 0;
    await withServer(
      tester,
      (_) async => json(
        chat([message(1, 'Hola'), if (++loads > 1) message(2, 'Ya salgo')]),
      ),
      () async {
        expect(find.text('Hola'), findsOneWidget);
        expect(loads, 1);
        await tester.pump(const Duration(seconds: 15));
        await settle(tester);
        expect(loads, 2);
      },
    );
  });
}
