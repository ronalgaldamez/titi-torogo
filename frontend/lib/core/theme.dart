import 'package:flutter/material.dart';

import 'app_icons.dart';

/// Identidad visual de ToroGo: blanco, texto casi negro y UN color de acción
/// (el coral). El marino y el amarillo del logo quedan para lo más importante.
class AppTheme {
  /// La letra de la app. El tema ya la pone en todo, menos en el `textStyle` de
  /// un botón: ese reemplaza al del tema y tiene que decirla.
  static const String font = 'Inter';

  /// Teal oscuro del logo, para detalles sobre [tealSoft].
  static const Color tealDeep = Color(0xFF0A6C7D);

  /// Coral de la gorra y de la bolsa "GO".
  ///
  /// Es el color de ACCION: botones, precios, promociones. Las apps de
  /// delivery siempre reservan un tono calido para el boton principal,
  /// aunque su marca sea de otro color (mira el naranja del "Add to cart"
  /// en tus dos referencias).
  static const Color coral = Color(0xFFE64A2E);

  /// Coral oscuro para botones con texto blanco legible.
  static const Color coralDeep = Color(0xFFC63B23);

  /// Azul marino de los contornos del logo.
  static const Color navy = Color(0xFF14395C);

  /// Fondo claro de marca, para paneles suaves (avisos, estados vacios).
  static const Color tealSoft = Color(0xFFE0F2F5);

  /// Tono suave de respaldo para la portada de un restaurante, por id.
  ///
  /// Vive en el tema y no dentro de cada pantalla por una razon concreta: la
  /// tarjeta del Home y el encabezado de la carta tienen que pintar el MISMO
  /// color para el mismo restaurante. Si cada uno eligiera el suyo, el local
  /// cambiaria de color al abrirlo.
  static List<Color> coverFor(int id) => _covers[id % _covers.length];

  static const List<List<Color>> _covers = <List<Color>>[
    <Color>[Color(0xFFF4E9E2), ink],
    <Color>[Color(0xFFE8EEE6), ink],
    <Color>[Color(0xFFECEAF3), ink],
    <Color>[Color(0xFFF6EEDD), ink],
  ];

  // ------------------- Rediseño del cliente (dic. 2026) -------------------
  // Blanco limpio, texto casi negro y UN color de accion (el coral del punto
  // del logo). Los colores del logo real (marino y amarillo) quedan para la
  // marca; el oro es solo para la insignia de los destacados.

  static const Color ink = Color(0xFF16181D);
  static const Color inkMuted = Color(0xFF5F6672);
  static const Color line = Color(0xFFECEDEF);
  static const Color fill = Color(0xFFF3F4F6);

  /// Verde y ambar con contraste suficiente para texto sobre blanco.
  static const Color success = Color(0xFF157A45);
  static const Color warning = Color(0xFF8A5A00);
  static const Color brandNavy = Color(0xFF052D3B);
  static const Color brandYellow = Color(0xFFFFCC00);

  /// Tonos suaves para los cuadros de categorias, en orden.
  static const List<Color> categoryTints = <Color>[
    Color(0xFFFBEDE3),
    Color(0xFFFDF3D9),
    Color(0xFFEEF3E6),
    Color(0xFFF1EAE4),
    Color(0xFFE6EFF3),
    Color(0xFFF6E9EE),
  ];

  /// Tema claro de toda la app.
  static ThemeData light() {
    final base = ThemeData(
      fontFamily: font,
      // Material separa las letras pensando en Roboto; Inter no lo necesita.
      typography: Typography.material2021(
        englishLike: Typography.englishLike2021.apply(letterSpacingFactor: 0),
      ),
    );
    const scheme = ColorScheme.light(
      primary: coral,
      onPrimary: Colors.white,
      secondary: ink,
      onSecondary: Colors.white,
      secondaryContainer: fill,
      onSecondaryContainer: ink,
      error: coralDeep,
      onError: Colors.white,
      surface: Colors.white,
      onSurface: ink,
      onSurfaceVariant: inkMuted,
      outline: Color(0xFFC9CDD2),
      outlineVariant: line,
      surfaceContainerHighest: fill,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    const label = TextStyle(
      fontFamily: font,
      fontSize: 16,
      fontWeight: FontWeight.w700,
    );
    const title = TextStyle(
      fontFamily: font,
      color: ink,
      fontSize: 20,
      fontWeight: FontWeight.w800,
    );
    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.white,
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      iconTheme: const IconThemeData(color: ink),
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) => const Icon(AppIcons.back),
        closeButtonIconBuilder: (_) => const Icon(AppIcons.close),
      ),
      dividerTheme: const DividerThemeData(color: line, space: 1),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: title,
      ),
      dialogTheme: const DialogThemeData(titleTextStyle: title),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        // Sin óvalo: la pestaña elegida se nota por el color y el grosor.
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? ink : inkMuted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected ? ink : inkMuted,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: coral,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 52),
          shape: shape,
          textStyle: label,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size(64, 48),
          side: const BorderSide(color: Color(0xFFC9CDD2), width: 1.5),
          shape: shape,
          textStyle: label,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          textStyle: const TextStyle(
            fontFamily: font,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fill,
        hintStyle: const TextStyle(color: inkMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

/// Escala de espaciado.
///
/// Usar SIEMPRE estos valores en vez de numeros sueltos. Es lo que hace que
/// todas las pantallas se sientan de la misma familia, aunque las escriba
/// alguien distinto meses despues.
class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

/// Radios de las esquinas.
class AppRadius {
  static const double card = 20;
  static const double image = 16;
  static const double pill = 100;
}
