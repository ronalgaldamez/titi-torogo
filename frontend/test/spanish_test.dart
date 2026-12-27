import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torogo/features/auth/login_screen.dart';
import 'package:torogo/main.dart';

void main() {
  testWidgets('Los textos de Flutter salen en español y la hora con AM/PM', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: ToroGoApp()));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(LoginScreen));
    final texts = MaterialLocalizations.of(context);
    expect(texts.backButtonTooltip, 'Atrás');
    expect(texts.copyButtonLabel, 'Copiar');
    expect(texts.formatCompactDate(DateTime(2026, 12, 27)), '27/12/2026');
    expect(texts.timeOfDayFormat(), TimeOfDayFormat.h_colon_mm_space_a);

    showDatePicker(
      context: context,
      initialDate: DateTime(2026, 12, 27),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    await tester.pumpAndSettle();
    expect(find.text('diciembre de 2026'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
  });
}
