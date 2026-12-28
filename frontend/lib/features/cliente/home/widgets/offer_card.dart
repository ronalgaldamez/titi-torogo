import 'package:flutter/material.dart';

import '../../../../core/theme.dart';
import '../../pedido/order_presentation.dart';
import '../../restaurante/restaurant_profile_widgets.dart';
import '../home_repository.dart';
import 'restaurant_card.dart';

/// Las que siguen vigentes: el Inicio puede llevar horas abierto.
List<HomeOffer> currentOffers(List<HomeOffer> offers) => [
  for (final offer in offers)
    if (offer.product.offerEndsAt?.isAfter(DateTime.now()) ?? false) offer,
];

/// Las diez del Inicio, con tres por local como mucho: uno solo no llena la fila.
List<HomeOffer> homeOffers(List<HomeOffer> offers) {
  final shown = <int, int>{};
  return [
    for (final offer in offers)
      if (shown.update(offer.restaurant.id, (n) => n + 1, ifAbsent: () => 1) <=
          3)
        offer,
  ].take(10).toList();
}

/// «Hasta 9:00 PM» si termina hoy; si no, el último día que vale.
String offerEnds(DateTime end, DateTime now) {
  final local = end.toLocal();
  // La que termina a medianoche todavía es de hoy.
  final last = local.subtract(const Duration(seconds: 1));
  if (DateUtils.isSameDay(last, now)) {
    return 'Hasta ${OrderPresentation.time(local)}';
  }
  return 'Hasta ${OrderPresentation.date(last).substring(0, 5)}';
}

/// Un plato en oferta: descuento, hasta cuándo, local y precio.
class OfferCard extends StatelessWidget {
  const OfferCard({
    required this.offer,
    required this.onTap,
    this.width = 164,
    super.key,
  });

  final HomeOffer offer;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final product = offer.product;
    final percent = product.discountPercent;
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ProductPhoto(
                  product: product,
                  size: width,
                  height: width * .72,
                  canAdd: false,
                ),
                Positioned(
                  left: 8,
                  top: 8,
                  child: PhotoTag(
                    percent > 0 ? '-$percent%' : 'Oferta',
                    background: AppTheme.coralDeep,
                    color: Colors.white,
                  ),
                ),
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  // Con letra grande se achica en vez de tapar el descuento.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: PhotoTag(
                      offerEnds(product.offerEndsAt!, DateTime.now()),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              product.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.ink,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              offer.restaurant.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.inkMuted, fontSize: 13),
            ),
            const SizedBox(height: 2),
            ProductPrice(product: product),
          ],
        ),
      ),
    );
  }
}
