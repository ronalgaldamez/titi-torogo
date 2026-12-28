import 'package:flutter/material.dart';

import '../../../../core/theme.dart';
import '../../../../models/restaurant.dart';
import 'restaurant_card.dart';

const localTitle = 'Sabor de mi pueblo';
const localSubtitle =
    'Comedores, pupuserías y tiendas de aquí. '
    'Con tu pedido apoyás a tu gente.';
const _brown = Color(0xFF8A5110);

/// La franja crema del Inicio con los negocios de aquí.
class LocalSection extends StatelessWidget {
  const LocalSection({
    required this.restaurants,
    required this.side,
    required this.onOpen,
    required this.onAll,
    super.key,
  });

  final List<Restaurant> restaurants;
  final EdgeInsets side;
  final ValueChanged<Restaurant> onOpen;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFFFF7EA),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: side,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'NEGOCIOS DE LA ZONA',
                  style: TextStyle(
                    color: _brown,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .6,
                  ),
                ),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        localTitle,
                        style: TextStyle(
                          color: AppTheme.ink,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.4,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: onAll,
                      child: const Text('Ver todos'),
                    ),
                  ],
                ),
                const Text(
                  localSubtitle,
                  style: TextStyle(color: Color(0xFF5F5446), fontSize: 14),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: side,
            // Todas del alto de la más alta, también con letra grande.
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  for (final restaurant in restaurants)
                    _LocalCard(
                      key: ValueKey(restaurant.id),
                      restaurant: restaurant,
                      onTap: () => onOpen(restaurant),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _LocalCard extends StatelessWidget {
  const _LocalCard({required this.restaurant, required this.onTap, super.key});

  final Restaurant restaurant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final description = restaurant.description?.trim() ?? '';
    return SizedBox(
      width: 230,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 120,
                  width: double.infinity,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: RestaurantCover(restaurant: restaurant),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    // Sin portada, el logo ya va arriba en grande.
                    if (restaurant.coverUrl != null &&
                        restaurant.logoUrl != null) ...[
                      ClipOval(
                        child: Image.network(
                          restaurant.logoUrl!,
                          webHtmlElementStrategy:
                              WebHtmlElementStrategy.fallback,
                          width: 36,
                          height: 36,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            restaurant.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            [
                              if (restaurant.foodCategories.isNotEmpty)
                                restaurant.foodCategories.first.name,
                              if (restaurant.distanceKm != null)
                                '${restaurant.distanceKm!.toStringAsFixed(1)} km',
                            ].join(' · '),
                            style: const TextStyle(
                              color: AppTheme.inkMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppTheme.ink, fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
