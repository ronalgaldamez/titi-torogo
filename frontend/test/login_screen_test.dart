import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/core/api_client.dart';
import 'package:torogo/core/auth_storage.dart';
import 'package:torogo/core/theme.dart';
import 'package:torogo/core/widgets/web_layout.dart';
import 'package:torogo/features/auth/auth_repository.dart';
import 'package:torogo/features/auth/login_screen.dart';
import 'package:torogo/models/user.dart';

void main() {
  testWidgets(
    'En compu: foto al lado, campos con nombre y contraseñas juntas',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1366, 650);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      var skipped = 0;
      Map<String, dynamic>? sent;
      final client = MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'message': 'Probá otra vez.'}), 422);
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LoginScreen(
            repository: AuthRepository(
              ApiClient(client: client),
              AuthStorage(),
            ),
            onAuthenticated: (_) {},
            onSkip: () => skipped++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WebBar), findsOneWidget);
      await tester.tap(find.text('Ver restaurantes sin cuenta'));
      expect(skipped, 1);
      expect(
        tester.getTopLeft(find.byType(TextFormField).first).dx,
        greaterThan(683),
      );
      // Sin esto, el lector de pantalla diría solo «cuadro de texto».
      final email = tester.getSemantics(find.byType(EditableText).first);
      expect(email, isSemantics(isTextField: true));
      expect(email.label, contains('Correo electrónico'));

      await tester.ensureVisible(find.text('Crear cuenta nueva'));
      await tester.tap(find.text('Crear cuenta nueva'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      expect(
        tester.getTopLeft(fields.at(2)).dy,
        tester.getTopLeft(fields.at(3)).dy,
      );
      await tester.enterText(fields.at(0), 'Ronal');
      await tester.enterText(fields.at(1), 'nuevo@example.com');
      await tester.enterText(fields.at(2), 'clave1234');
      await tester.enterText(fields.at(3), 'clave1234');
      await tester.tap(find.byTooltip('Mostrar contraseña').first);
      await tester.pump();
      expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
      await tester.ensureVisible(find.text('Crear mi cuenta'));
      await tester.tap(find.text('Crear mi cuenta'));
      await tester.pumpAndSettle();
      expect(sent?['password_confirmation'], 'clave1234');
      expect(find.text('Probá otra vez.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tablet baja con el teclado abierto: el texto de la foto se encoge.
      tester.view.physicalSize = const Size(1024, 600);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets(
    'Registro valida, conserva datos tras error y guarda la sesión sin duplicar envíos',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final storage = AuthStorage();
      final response = Completer<http.Response>();
      var requests = 0;
      User? authenticated;
      final client = MockClient((request) async {
        requests++;
        expect(request.url.path, endsWith('/register'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['name'], 'Ronal');
        expect(body['email'], 'nuevo@example.com');
        expect(body['password_confirmation'], 'clave1234');
        expect(body.containsKey('role'), isFalse);
        if (requests == 1) {
          return http.Response(
            jsonEncode({
              'errors': {
                'email': ['Ese correo ya esta registrado.'],
              },
            }),
            422,
          );
        }
        return response.future;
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
      await tester.ensureVisible(find.text('Crear cuenta nueva'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crear cuenta nueva'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      Future<void> enter(int index, String value) async {
        await tester.ensureVisible(fields.at(index));
        await tester.enterText(fields.at(index), value);
      }

      Future<void> submit() async {
        final button = find.widgetWithText(FilledButton, 'Crear mi cuenta');
        await tester.pumpAndSettle();
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pump();
      }

      await submit();
      expect(requests, 0);
      expect(
        find.text('Escribí tu nombre, con al menos 2 letras.'),
        findsOneWidget,
      );
      await enter(0, '  Ronal  ');
      await enter(1, 'nuevo@example.com');
      await enter(2, 'corta');
      await enter(3, 'distinta');
      await submit();
      expect(find.text('Usá al menos 8 caracteres.'), findsOneWidget);
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
      expect(requests, 0);
      await enter(2, 'clave1234');
      await enter(3, 'clave1234');
      await submit();
      await tester.pumpAndSettle();
      expect(find.text('Ese correo ya esta registrado.'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(fields.first).controller!.text,
        '  Ronal  ',
      );
      expect(
        tester.widget<TextFormField>(fields.at(2)).controller!.text,
        'clave1234',
      );
      expect(await storage.readToken(), isNull);
      await submit();
      expect(requests, 2);
      expect(
        tester.widget<TextButton>(find.byType(TextButton)).onPressed,
        isNull,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(requests, 2);
      response.complete(
        http.Response(
          jsonEncode({
            'token': 'test-token',
            'user': {
              'id': 77,
              'name': 'Ronal',
              'email': 'nuevo@example.com',
              'role': 'client',
              'role_label': 'Cliente',
            },
          }),
          201,
        ),
      );
      await tester.pumpAndSettle();
      expect(authenticated?.id, 77);
      expect(await storage.readToken(), 'test-token');
      expect(await storage.readRole(), 'client');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('¿Ya tenés cuenta? Entrá'));
      await tester.tap(find.text('¿Ya tenés cuenta? Entrá'));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).last)
            .controller!
            .text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Login conserva validación, contraseña y explorar con teclado en móvil angosto',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      var explored = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LoginScreen(
            onAuthenticated: (_) => fail('No debe autenticar campos vacíos.'),
            onSkip: () => explored = true,
          ),
        ),
      );
      expect(find.textContaining('Pedí cerca.'), findsOneWidget);
      final submit = find.widgetWithText(FilledButton, 'Entrar');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Escribí tu correo.'), findsOneWidget);
      expect(find.text('Escribí tu contraseña.'), findsOneWidget);
      final password = find.byType(TextFormField).last;
      await tester.ensureVisible(password);
      await tester.enterText(password, 'clave de prueba');
      final visibility = find.byTooltip('Mostrar contraseña');
      await tester.ensureVisible(visibility);
      await tester.tap(visibility);
      await tester.pump();
      expect(
        tester.widget<EditableText>(find.byType(EditableText).last).obscureText,
        isFalse,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      final explore = find.text('Ver restaurantes sin cuenta');
      await tester.ensureVisible(explore);
      await tester.pumpAndSettle();
      await tester.tap(explore);
      await tester.pump();
      expect(explored, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Atrás en Crear cuenta vuelve a Entrar y conserva el correo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: LoginScreen(onAuthenticated: (_) {}, onSkip: () {}),
      ),
    );
    await tester.tap(find.text('Crear cuenta nueva'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(1), 'yo@example.com');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Entrá a tu cuenta'), findsOneWidget);
    expect(find.text('yo@example.com'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
