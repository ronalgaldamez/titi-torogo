import 'package:flutter/material.dart';

/// Identidad visual de ToroGo.
///
/// La paleta sale DIRECTAMENTE del logo de la marca, no de la imaginacion:
///
///   Teal ....... el fondo del logo        -> color principal
///   Amarillo ... el pajarito              -> acento y avisos
///   Rojo ....... la gorra y la bolsa "GO" -> alertas y promociones
///   Menta ...... las alas                 -> detalles suaves
///   Azul marino   los contornos           -> TEXTOS (en vez de negro puro)
///
/// Son 5 colores y ninguno mas. Eso es lo que pide el AGENDS: "paleta
/// limitada y consistente". Todo lo demas (tonos claros, bordes, fondos)
/// lo deriva Material 3 a partir de estos.
class AppTheme {
  static const discoveryBackground = Color(0xFF102E3C);
  static const discoveryPaper = Color(0xFFFFF8ED);
  static const discoveryMuted = Color(0xFFB0C0C6);
  static const discoveryAccent = Color(0xFFFF825E);
  // ------------------------ Paleta de marca ------------------------

  /// Teal del fondo del logo. Es EL color de ToroGo.
  static const Color teal = Color(0xFF1290A5);

  /// Teal mas oscuro, para cuando hace falta mas contraste.
  static const Color tealDeep = Color(0xFF0A6C7D);

  /// Amarillo del pajarito.
  static const Color yellow = Color(0xFFF5D21F);

  /// Coral de la gorra y de la bolsa "GO".
  ///
  /// Es el color de ACCION: botones, precios, promociones. Las apps de
  /// delivery siempre reservan un tono calido para el boton principal,
  /// aunque su marca sea de otro color (mira el naranja del "Add to cart"
  /// en tus dos referencias).
  static const Color coral = Color(0xFFE64A2E);

  /// Coral oscuro para botones con texto blanco legible.
  static const Color coralDeep = Color(0xFFC63B23);

  /// Verde menta de las alas.
  static const Color mint = Color(0xFF4EC3AE);

  /// Azul marino de los contornos: el color de TODOS los textos.
  /// Usar marino en vez de negro es lo que hace que la app se sienta
  /// de la misma familia que el logo.
  static const Color navy = Color(0xFF14395C);

  /// Fondo de las pantallas.
  ///
  /// Es un blanco CALIDO, con un dejo rosado, y no un gris frio. Ese detalle
  /// es el que hacia que la referencia 1 se viera acogedora: el blanco puro
  /// se siente a hospital, el calido se siente a comida.
  static const Color background = Color(0xFFFCF6F4);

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

  /// Tema claro de las pantallas del cliente. Se aplica encima del tema de
  /// la app para no cambiar todavia las pantallas del restaurante y del
  /// motorista, que se rediseñan despues.
  static ThemeData client(ThemeData base) {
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
    const label = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.white,
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      iconTheme: const IconThemeData(color: ink),
      dividerTheme: const DividerThemeData(color: line, space: 1),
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
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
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

  static ThemeData light() {
    final ColorScheme scheme =
        ColorScheme.fromSeed(
          seedColor: teal,
          brightness: Brightness.light,
        ).copyWith(
          primary: teal,
          onPrimary: Colors.white,
          secondary: yellow,
          onSecondary: navy,
          tertiary: mint,
          onTertiary: navy,
          error: coral,
          onError: Colors.white,
          surface: Colors.white,
          onSurface: navy,
          surfaceContainerHighest: const Color(0xFFE3EBEF),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // Fondo gris muy claro + tarjetas blancas: las tarjetas se separan
      // solas, sin sombras fuertes ni bordes marcados.
      scaffoldBackgroundColor: background,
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
