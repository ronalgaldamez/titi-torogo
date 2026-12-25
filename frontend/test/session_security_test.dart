import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/api_client.dart';
import 'package:torogo/core/auth_storage.dart';
import 'package:torogo/features/auth/login_screen.dart';
import 'package:torogo/main.dart';

void main() {
  tearDown(() => ApiClient.onUnauthorized = null);

  test('La sesión en texto plano se mueve al almacenamiento seguro', () async {
    SharedPreferences.setMockInitialValues({
      'torogo_token': 'viejo',
      'torogo_role': 'courier',
    });
    final storage = AuthStorage();

    expect(await storage.readToken(), 'viejo');
    expect(await storage.readRole(), 'courier');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('torogo_token'), isNull);
    expect(prefs.getString('torogo_role'), isNull);

    await storage.clear();
    expect(await storage.readToken(), isNull);
    expect(await storage.readRole(), isNull);
  });

  test('Guardar sesión no deja copia en texto plano', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = AuthStorage();
    await storage.saveSession(token: 'nuevo', role: 'client');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('torogo_token'), isNull);
    expect(prefs.getString('torogo_role'), isNull);
    expect(await storage.readToken(), 'nuevo');
  });

  test('Al reinstalar no se abre la sesión que quedó en el Keychain', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'torogo_token': 'de-la-instalacion-anterior',
      'torogo_role': 'client',
    });

    expect(await AuthStorage().readToken(), isNull);
    expect(await AuthStorage().readRole(), isNull);
  });

  testWidgets('Un 401 cierra las pantallas abiertas y vuelve al login', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'torogo_token': 't',
      'torogo_role': 'client',
    });
    await tester.pumpWidget(const ProviderScope(child: ToroGoApp()));
    await tester.pump();
    await tester.pump();
    expect(find.byType(LoginScreen), findsNothing);

    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Detalle')),
          ),
        );
    await tester.pumpAndSettle();
    expect(find.text('Detalle'), findsOneWidget);

    // Dos peticiones que fallan juntas: un solo cierre de sesión.
    ApiClient.onUnauthorized!();
    ApiClient.onUnauthorized!();
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Detalle'), findsNothing);
    expect(find.text('Tu sesión venció. Volvé a entrar.'), findsOneWidget);
    expect(await AuthStorage().readToken(), isNull);
  });

  test('Un 401 con token avisa que la sesión venció; sin token no', () async {
    var calls = 0;
    ApiClient.onUnauthorized = () => calls++;
    final client = MockClient(
      (_) async => http.Response('{"message":"Unauthenticated."}', 401),
    );

    await expectLater(
      ApiClient(client: client, authToken: 't').get('/me'),
      throwsA(isA<ApiException>()),
    );
    expect(calls, 1);

    await expectLater(
      ApiClient(client: client).post('/login'),
      throwsA(isA<ApiException>()),
    );
    expect(calls, 1);
  });

  test('Un 403 no cierra la sesión', () async {
    var calls = 0;
    ApiClient.onUnauthorized = () => calls++;
    final client = MockClient((_) async => http.Response('{}', 403));

    await expectLater(
      ApiClient(client: client, authToken: 't').get('/courier/orders'),
      throwsA(isA<ApiException>()),
    );
    expect(calls, 0);
  });
}
