import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/features/auth/login_screen.dart';
import 'package:torogo/main.dart';

void main() {
  testWidgets('Una fila se desliza arrastrando con el mouse', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: ToroGoApp()));
    await tester.pumpAndSettle();

    final row = ScrollController();
    addTearDown(row.dispose);
    Navigator.of(tester.element(find.byType(LoginScreen))).push(
      MaterialPageRoute<void>(
        builder: (_) => ListView(
          controller: row,
          scrollDirection: Axis.horizontal,
          children: const [SizedBox(width: 3000)],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ListView).last,
      const Offset(-300, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(row.offset, greaterThan(200));
  });
}
