import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/api_client.dart';
import 'package:torogo/core/auth_storage.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/features/auth/auth_repository.dart';
import 'package:torogo/features/auth/login_screen.dart';
import 'package:torogo/features/shared/account_profile.dart';
import 'package:torogo/models/user.dart';

const _user = {
  'id': 7,
  'name': 'Cliente Demo',
  'email': 'yo@example.com',
  'role': 'client',
  'role_label': 'Cliente',
};

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('Recupera la contraseña con el código y entra', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final storage = AuthStorage();
    var codes = 0;
    User? authenticated;
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['email'], 'yo@example.com');
      if (request.url.path.endsWith('/password/code')) {
        codes++;
        return _json({'message': 'ok'});
      }
      expect(request.url.path, endsWith('/password/reset'));
      expect(body['password'], 'clave-nueva');
      return body['code'] == '482913'
          ? _json({'token': 'nuevo', 'user': _user})
          : _json({
              'errors': {
                'code': ['El código no es correcto o ya venció.'],
              },
            }, 422);
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: LoginScreen(
          repository: AuthRepository(ApiClient(client: client), storage),
          onAuthenticated: (user) => authenticated = user,
          onSkip: () {},
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, 'yo@example.com');
    await tapText(tester, '¿Olvidaste tu contraseña?');
    expect(find.text('yo@example.com'), findsOneWidget);
    await tapText(tester, 'Mandarme el código');
    expect(codes, 1);
    expect(find.text('Revisá tu correo'), findsOneWidget);

    // No deja pedir otro hasta que pase el minuto.
    expect(find.textContaining('Pedir otro en'), findsOneWidget);
    await tester.pump(const Duration(seconds: 61));
    await tapText(tester, 'Pedir otro código');
    expect(codes, 2);

    await tester.enterText(find.byType(TextFormField), 'clave-nueva');
    await tapText(tester, 'Guardar y entrar');
    expect(find.text('Escribí los 6 números del código.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '111111');
    await tapText(tester, 'Guardar y entrar');
    expect(find.text('El código no es correcto o ya venció.'), findsOneWidget);
    expect(authenticated, isNull);

    await tester.enterText(find.byType(TextField).first, '482913');
    await tapText(tester, 'Guardar y entrar');
    await tester.pumpAndSettle();
    expect(authenticated?.id, 7);
    expect(await storage.readToken(), 'nuevo');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Atrás desde el código vuelve al correo', (tester) async {
    var codes = 0;
    final client = MockClient((_) async {
      codes++;
      return _json({'message': 'ok'});
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: LoginScreen(
          repository: AuthRepository(ApiClient(client: client), AuthStorage()),
          onAuthenticated: (_) {},
          onSkip: () {},
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, 'yo@example.com');
    await tapText(tester, '¿Olvidaste tu contraseña?');
    await tapText(tester, 'Mandarme el código');
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Recuperá tu contraseña'), findsOneWidget);
    // Con el mismo correo vuelve al código que ya tiene, sin pedir otro.
    await tapText(tester, 'Mandarme el código');
    expect(find.text('Revisá tu correo'), findsOneWidget);
    expect(codes, 1);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Entrá a tu cuenta'), findsOneWidget);
  });

  testWidgets('Perfil abre la ayuda y elimina la cuenta con la contraseña', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = AuthStorage();
    var deletedCalls = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/me/delete')) {
        final password =
            (jsonDecode(request.body) as Map<String, dynamic>)['password'];
        return password == 'correcta'
            ? _json({'message': 'Tu cuenta se eliminó.'})
            : _json({
                'errors': {
                  'password': ['Esa no es tu contraseña.'],
                },
              }, 422);
      }
      return request.url.path.endsWith('/orders')
          ? _json({'orders': <dynamic>[]})
          : _json(_user);
    });
    addTearDown(client.close);
    await storage.saveSession(token: 'test', role: 'client');
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: AccountProfile(
              onLogout: () {},
              onDeleted: () => deletedCalls++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('PRÓXIMAMENTE'), findsNothing);
      await tapText(tester, 'Centro de ayuda');
      await tester.pumpAndSettle();
      await tapText(tester, 'Quiero cancelar mi pedido');
      await tester.pumpAndSettle();
      expect(find.textContaining('Podés cancelarlo'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tapText(tester, 'Eliminar mi cuenta');
      await tester.pumpAndSettle();
      await tapText(tester, 'Eliminar para siempre');
      expect(find.text('Escribí tu contraseña.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'mala');
      await tapText(tester, 'Eliminar para siempre');
      await tester.pumpAndSettle();
      expect(find.text('Esa no es tu contraseña.'), findsOneWidget);
      expect(deletedCalls, 0);
      expect(await storage.readToken(), 'test');

      await tester.enterText(find.byType(TextFormField), 'correcta');
      await tapText(tester, 'Eliminar para siempre');
      await tester.pumpAndSettle();
      expect(deletedCalls, 1);
      expect(await storage.readToken(), isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }, () => client);
  });
}
