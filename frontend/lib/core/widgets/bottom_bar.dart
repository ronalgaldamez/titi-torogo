import 'package:flutter/material.dart';

import '../theme.dart';

/// La barra de abajo de los tres perfiles.
class BottomBar extends StatelessWidget {
  const BottomBar({
    required this.selected,
    required this.onSelected,
    required this.items,
    super.key,
  });

  final int selected;
  final ValueChanged<int> onSelected;
  final List<(IconData, String)> items;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AppTheme.line)),
    ),
    child: NavigationBar(
      selectedIndex: selected,
      onDestinationSelected: onSelected,
      destinations: [
        for (final (icon, label) in items)
          NavigationDestination(icon: Icon(icon), label: label),
      ],
    ),
  );
}
