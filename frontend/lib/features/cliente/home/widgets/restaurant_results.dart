import 'package:flutter/material.dart';

import '../../../../core/theme.dart';
import '../../../../core/widgets/web_layout.dart';
import '../../../../models/restaurant.dart';
import 'restaurant_card.dart';

/// Los abiertos y, abajo y apagados, los cerrados. Va suelto dentro de un
/// ListView para que cada fila se arme solo al acercarse.
List<Widget> restaurantResults(
  BuildContext context, {
  required List<Restaurant> restaurants,
  required EdgeInsets side,
  required ValueChanged<Restaurant> onOpen,
}) {
  final open = restaurants.where((r) => r.isOpen).toList();
  final closed = restaurants.where((r) => !r.isOpen).toList();
  return [
    if (isWide(context))
      Padding(
        padding: side,
        child: _RestaurantGrid(restaurants: open, onOpen: onOpen),
      )
    else
      for (final restaurant in open)
        Padding(
          padding: side,
          child: RestaurantCard(
            restaurant: restaurant,
            onTap: () => onOpen(restaurant),
          ),
        ),
    if (closed.isNotEmpty)
      Container(
        margin: side.copyWith(top: AppSpacing.md),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F7F8),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Cerrados ahora',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  closed.length == 1 ? '1 local' : '${closed.length} locales',
                  style: const TextStyle(
                    color: AppTheme.inkMuted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            for (final restaurant in closed)
              RestaurantCard(
                restaurant: restaurant,
                onTap: () => onOpen(restaurant),
              ),
          ],
        ),
      ),
  ];
}

/// Los restaurantes en tarjetas, tres por fila (computadora).
class _RestaurantGrid extends StatelessWidget {
  const _RestaurantGrid({required this.restaurants, required this.onOpen});

  final List<Restaurant> restaurants;
  final ValueChanged<Restaurant> onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Wrap(
      spacing: 24,
      runSpacing: 28,
      children: [
        for (final restaurant in restaurants)
          RestaurantFeatureCard(
            restaurant: restaurant,
            width: (box.maxWidth - 48) / 3,
            onTap: () => onOpen(restaurant),
          ),
      ],
    ),
  );
}
