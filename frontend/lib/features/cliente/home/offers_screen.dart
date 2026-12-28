import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/restaurant.dart';
import '../../shared/brand_widgets.dart';
import '../carrito/cart_bar.dart';
import '../carrito/cart_provider.dart';
import 'home_repository.dart';
import 'widgets/offer_card.dart';

/// Todas las ofertas vigentes de la zona.
class OffersScreen extends ConsumerStatefulWidget {
  const OffersScreen({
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
  ConsumerState<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends ConsumerState<OffersScreen> {
  bool _nearest = false;

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    var offers = currentOffers(widget.data.offers);
    if (_nearest) {
      // Los locales ya vienen del más cercano al más lejano.
      offers = [
        for (final restaurant in widget.data.restaurants)
          ...offers.where((offer) => offer.restaurant.id == restaurant.id),
      ];
    }
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: wide
          ? WebBar(actions: [CartButton(onLogin: widget.onLogin)])
          : AppBar(backgroundColor: Colors.white),
      bottomNavigationBar: wide || ref.watch(cartProvider).isEmpty
          ? null
          : CartBar(onLogin: widget.onLogin),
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
                'Ofertas de hoy',
                style: TextStyle(
                  color: AppTheme.ink,
                  fontSize: 28,
                  letterSpacing: -.6,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                offers.isEmpty
                    ? 'Las ofertas ya terminaron. Volvé más tarde.'
                    : 'Precios especiales por tiempo limitado',
                style: const TextStyle(color: AppTheme.inkMuted, fontSize: 14),
              ),
              const SizedBox(height: 14),
              if (offers.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterPill(
                      label: 'Mayor descuento',
                      selected: !_nearest,
                      onTap: () => setState(() => _nearest = false),
                    ),
                    FilterPill(
                      label: 'Más cerca',
                      selected: _nearest,
                      onTap: () => setState(() => _nearest = true),
                    ),
                  ],
                ),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, box) {
                  final columns = (box.maxWidth / 240).ceil().clamp(2, 5);
                  return Wrap(
                    spacing: 14,
                    runSpacing: 20,
                    children: [
                      for (final offer in offers)
                        OfferCard(
                          key: ValueKey('offer-${offer.product.id}'),
                          offer: offer,
                          width: (box.maxWidth - 14 * (columns - 1)) / columns,
                          onTap: () => widget.onOpen(offer.restaurant),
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
}
