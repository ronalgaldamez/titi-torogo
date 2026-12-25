import 'package:flutter/material.dart';

import '../../../models/order.dart';

/// Estilo oscuro del restaurante, hasta que se rediseñe, más
/// la fecha y el icono de estado que también usan los demás.
class OrderPresentation {
  static const background = Color(0xFF102F3B);
  static const surface = Color(0xFF193D49);
  static const ink = Color(0xFFFFF9ED);
  static const muted = Color(0xFFB0C4CC);
  static const coral = Color(0xFFFF805B);
  static const yellow = Color(0xFFFFCF16);
  static const line = Color(0x24FFFFFF);

  static ThemeData theme(BuildContext context) => Theme.of(context).copyWith(
    scaffoldBackgroundColor: background,
    textTheme: Theme.of(
      context,
    ).textTheme.apply(bodyColor: ink, displayColor: ink),
    colorScheme: const ColorScheme.dark(
      primary: coral,
      onPrimary: background,
      surface: background,
      onSurface: ink,
      onSurfaceVariant: muted,
      outline: muted,
      outlineVariant: line,
      surfaceContainerHighest: surface,
      error: coral,
    ),
    dividerColor: line,
    iconTheme: const IconThemeData(color: muted, size: 18),
  );

  static String date(DateTime value) {
    String two(int value) => value.toString().padLeft(2, '0');
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    return '${two(value.day)}/${two(value.month)}/${value.year} · '
        '$hour:${two(value.minute)} ${value.hour < 12 ? 'AM' : 'PM'}';
  }

  static IconData statusIcon(Order order) => switch (order.status) {
    'pending' => Icons.schedule_outlined,
    'accepted' || 'preparing' => Icons.soup_kitchen_outlined,
    'ready' => Icons.shopping_bag_outlined,
    'picked_up' => Icons.delivery_dining_outlined,
    'delivered' => Icons.check_circle_outline,
    _ => Icons.cancel_outlined,
  };
}
