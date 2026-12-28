import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/restaurant.dart';
import '../../shared/brand_widgets.dart';
import '../carrito/cart_bar.dart';
import '../carrito/cart_provider.dart';
import 'home_repository.dart';
import 'widgets/local_section.dart';
import 'widgets/restaurant_results.dart';

/// Todos los negocios de aquí, con filtro por comida.
class LocalScreen extends ConsumerStatefulWidget {
  const LocalScreen({
    required this.data,
    required this.onOpen,
    required this.onLogin,
    super.key,
  });

  final HomeData data;
  final ValueChanged<Restaurant> onOpen;

  /// Sin cuenta, al tocar «Entrar para pedir» en el carrito.
  final VoidCallback onLogin;

  @override
  ConsumerState<LocalScreen> createState() => _LocalScreenState();
}

class _LocalScreenState extends ConsumerState<LocalScreen> {
  int? _category;

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final side = wide
        ? pageSides(context)
        : const EdgeInsets.symmetric(horizontal: 20);
    final locals = widget.data.restaurants.where((r) => r.isLocal).toList();
    bool sells(Restaurant r, int id) => r.foodCategories.any((c) => c.id == id);
    // Solo las comidas que alguno vende: ningún filtro queda vacío.
    final categories = [
      for (final category in widget.data.categories)
        if (locals.any((r) => sells(r, category.id))) category,
    ];
    final category = _category;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: wide
          ? WebBar(actions: [CartButton(onLogin: widget.onLogin)])
          : AppBar(backgroundColor: Colors.white),
      bottomNavigationBar: wide || ref.watch(cartProvider).isEmpty
          ? null
          : CartBar(onLogin: widget.onLogin),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.only(top: wide ? 28 : 0, bottom: 32),
          children: [
            Padding(
              padding: side,
              child: const Text(
                localTitle,
                style: TextStyle(
                  color: AppTheme.ink,
                  fontSize: 28,
                  letterSpacing: -.6,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: side,
              child: const Text(
                localSubtitle,
                style: TextStyle(color: AppTheme.inkMuted, fontSize: 14),
              ),
            ),
            if (categories.length > 1) ...[
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: side,
                child: Row(
                  spacing: 8,
                  children: [
                    FilterPill(
                      label: 'Todos',
                      selected: category == null,
                      onTap: () => setState(() => _category = null),
                    ),
                    for (final option in categories)
                      FilterPill(
                        label: option.name,
                        selected: category == option.id,
                        onTap: () => setState(() => _category = option.id),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            ...restaurantResults(
              context,
              restaurants: category == null
                  ? locals
                  : locals.where((r) => sells(r, category)).toList(),
              side: side,
              onOpen: widget.onOpen,
            ),
          ],
        ),
      ),
    );
  }
}
