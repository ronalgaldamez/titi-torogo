import 'package:flutter/material.dart';

import '../theme.dart';

/// El logotipo escrito, con los colores del logo real.
class ToroGoWordmark extends StatelessWidget {
  const ToroGoWordmark({this.color = AppTheme.brandNavy, super.key});

  /// Color de "toro": marino sobre blanco, blanco sobre marino.
  final Color color;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: 'toro',
          style: TextStyle(color: color),
        ),
        const TextSpan(
          text: 'go',
          style: TextStyle(color: AppTheme.brandYellow),
        ),
        const TextSpan(
          text: '.',
          style: TextStyle(color: Color(0xFFFF6245)),
        ),
      ],
    ),
    semanticsLabel: 'ToroGo',
    style: const TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      letterSpacing: -1.4,
    ),
  );
}
