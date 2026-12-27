import 'package:flutter/material.dart';

import '../../models/food_category.dart';
import '../api_client.dart';
import '../theme.dart';

/// El dibujo de una categoria: la imagen que suba el admin; si no hay, el
/// dibujo propio de ToroGo segun el nombre; y si tampoco, un icono general.
class FoodCategoryIcon extends StatelessWidget {
  const FoodCategoryIcon({
    required this.category,
    this.size = 24,
    this.color = AppTheme.tealDeep,
    super.key,
  });
  final FoodCategory category;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final drawing = foodDrawingFor(category.name);
    final fallback = drawing != null
        ? CustomPaint(
            size: Size.square(size),
            painter: _FoodPainter(drawing, color),
          )
        : Icon(
            switch (category.iconKey) {
              'burger' => Icons.lunch_dining_rounded,
              'menu' => Icons.restaurant_menu_rounded,
              'fastfood' => Icons.fastfood_rounded,
              'rice' => Icons.rice_bowl_rounded,
              'all' => Icons.apps_rounded,
              _ => Icons.restaurant_rounded,
            },
            size: size,
            color: color,
          );
    final url = category.iconUrl;
    if (url == null || url.isEmpty) {
      return fallback;
    }
    return Image.network(
      Uri.parse(ApiClient.baseUrl).resolve(url).toString(),
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      width: size,
      height: size,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      errorBuilder: (_, error, stackTrace) => fallback,
    );
  }
}

/// Los dibujos aprobados en las maquetas, en un cuadro de 24 × 24. Es el
/// formato de SVG con un espacio entre cada dato.
const _drawings = <String, String>{
  'pollo':
      'M 15 4 a 5 5 0 0 1 5 5 c 0 3 -3 5 -6 5 l -5 5 a 2 2 0 1 1 -3 -3 l 5 -5 c 0 -3 1 -7 4 -7 z',
  'pizza':
      'M 4 6 c 5 -3 11 -3 16 0 l -8 15 z M 9 9 l .01 0 M 14 10 l .01 0 M 12 14 l .01 0',
  'pupus': 'M 3 12 a 9 5 0 1 0 18 0 a 9 5 0 1 0 -18 0 M 7 12 c 2 -1 8 -1 10 0',
  'caf':
      'M 4 8 l 13 0 l 0 6 a 5 5 0 0 1 -5 5 l -3 0 a 5 5 0 0 1 -5 -5 z M 17 10 l 2 0 a 2 2 0 0 1 0 4 l -2 0 M 8 3 l 0 2 M 12 3 l 0 2',
  'hamburg':
      'M 4 11 a 8 6 0 0 1 16 0 z M 3 14 l 18 0 M 4 17 l 16 0 a 2 2 0 0 1 -2 3 l -12 0 a 2 2 0 0 1 -2 -3',
  'taco':
      'M 3 18 a 9 9 0 0 1 18 0 z M 5 11 a 2.6 2.6 0 0 1 3.5 -3.4 a 3.6 3.6 0 0 1 7 0 a 2.6 2.6 0 0 1 3.5 3.4 M 8 15 l .01 0 M 12 13 l .01 0 M 16 15 l .01 0',
  'tipic': 'M 5 19 c 0 -8 6 -14 14 -14 c 0 8 -6 14 -14 14 z M 5 19 l 9 -9',
  'postre': 'M 8 10 a 4 4 0 0 1 8 0 z M 8 10 l 4 11 l 4 -11',
  'marisco':
      'M 3 12 c 4 -5 10 -5 14 0 c -4 5 -10 5 -14 0 z M 17 12 l 4 -3 l 0 6 z M 8 11 l .01 0',
  'bebida': 'M 6 8 l 12 0 l -1.5 13 l -9 0 z M 12 8 l 2 -5 l 3 0',
  'desayuno': 'M 12 3 c 4 0 7 6 7 10 a 7 7 0 0 1 -14 0 c 0 -4 3 -10 7 -10 z',
  'china': 'M 3 11 l 18 0 a 9 9 0 0 1 -18 0 z M 8 3 l 3 8 M 14 3 l -1 8',
  'saludable':
      'M 12 21 c -5 -2 -8 -6 -8 -11 a 8 8 0 0 1 8 -6 a 8 8 0 0 1 8 6 c 0 5 -3 9 -8 11 z M 12 21 l 0 -13',
};

/// Se busca por nombre porque el admin crea las categorias escribiendolo.
String? foodDrawingFor(String name) {
  final lower = name.toLowerCase().replaceAll('í', 'i');
  for (final MapEntry(:key, :value) in _drawings.entries) {
    if (lower.contains(key)) return value;
  }
  return null;
}

class _FoodPainter extends CustomPainter {
  const _FoodPainter(this.drawing, this.color);

  final String drawing;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      _path(drawing),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  static Path _path(String drawing) {
    final path = Path();
    final data = drawing.split(' ').iterator;
    double next() {
      data.moveNext();
      return double.parse(data.current);
    }

    while (data.moveNext()) {
      switch (data.current) {
        case 'M':
          path.moveTo(next(), next());
        case 'l':
          path.relativeLineTo(next(), next());
        case 'c':
          path.relativeCubicTo(next(), next(), next(), next(), next(), next());
        case 'a':
          final radius = Radius.elliptical(next(), next());
          final rotation = next();
          final large = next() == 1;
          final clockwise = next() == 1;
          path.relativeArcToPoint(
            Offset(next(), next()),
            radius: radius,
            rotation: rotation,
            largeArc: large,
            clockwise: clockwise,
          );
        case 'z':
          path.close();
      }
    }
    return path;
  }

  @override
  bool shouldRepaint(_FoodPainter old) =>
      old.drawing != drawing || old.color != color;
}
