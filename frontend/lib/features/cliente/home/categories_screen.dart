import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../core/widgets/food_category_icon.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/food_category.dart';
import '../../../models/restaurant.dart';

/// Todas las categorias en cuadros. Devuelve el id de la que se toco.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({
    required this.categories,
    required this.restaurants,
    super.key,
  });

  final List<FoodCategory> categories;
  final List<Restaurant> restaurants;

  int _count(int id) => restaurants
      .where((r) => r.foodCategories.any((category) => category.id == id))
      .length;

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: wide ? const WebBar() : AppBar(backgroundColor: Colors.white),
      body: SafeArea(
        child: SingleChildScrollView(
          padding:
              (wide
                  ? pageSides(context)
                  : const EdgeInsets.symmetric(horizontal: 20)) +
              const EdgeInsets.only(bottom: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (wide) const SizedBox(height: 28),
              const Text(
                'Categorías',
                style: TextStyle(
                  color: AppTheme.ink,
                  fontSize: 28,
                  letterSpacing: -.6,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '¿Qué se te antoja hoy?',
                style: TextStyle(color: AppTheme.inkMuted, fontSize: 14),
              ),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, box) {
                  final columns = wide ? 6 : 3;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 16,
                    children: [
                      for (final (index, category) in categories.indexed)
                        SizedBox(
                          width: (box.maxWidth - 12 * (columns - 1)) / columns,
                          child: _tile(context, index, category),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, int index, FoodCategory category) {
    final count = _count(category.id);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(category.id),
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 96,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppTheme
                    .categoryTints[index % AppTheme.categoryTints.length],
                borderRadius: BorderRadius.circular(18),
              ),
              child: FoodCategoryIcon(
                category: category,
                size: category.iconUrl == null ? 34 : 48,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              category.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.ink,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              count == 1 ? '1 local' : '$count locales',
              style: const TextStyle(color: AppTheme.inkMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
