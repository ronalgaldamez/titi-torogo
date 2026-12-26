import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/restaurant.dart';
import 'cart_bar.dart';
import 'cart_item_line.dart';
import 'cart_provider.dart';

/// El pedido siempre a la vista, al lado de la carta (computadora).
class CartPanel extends ConsumerWidget {
  const CartPanel({required this.restaurant, super.key});

  final Restaurant restaurant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final notifier = ref.read(cartProvider.notifier);
    final fromAnother = cart.isNotEmpty && cart.restaurantId != restaurant.id;
    // De otro local no sabemos el envio: se ve al continuar.
    final fee = fromAnother ? null : restaurant.deliveryFee;

    return WebCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Tu pedido',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            cart.isEmpty
                ? 'Elegí un plato y aparece aquí.'
                : cart.restaurantName ?? restaurant.name,
            style: const TextStyle(color: AppTheme.inkMuted),
          ),
          if (cart.isNotEmpty) ...[
            for (final item in cart.items)
              CartItemLine(
                item: item,
                onDecrease: () => notifier.decrease(item.product.id),
                onIncrease: () => notifier.add(
                  item.product,
                  restaurantId: cart.restaurantId!,
                  restaurantName: cart.restaurantName ?? '',
                ),
              ),
            const SizedBox(height: 14),
            _row('Productos', cart.subtotal),
            if (fee != null) ...[
              _row('Envío', fee),
              _row('Total', Money.add([cart.subtotal, fee]), strong: true),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => openCheckout(context, canAddMore: !fromAnother),
              child: const Text('Continuar'),
            ),
            const SizedBox(height: 10),
            const Text(
              'Pagás en efectivo al recibir.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.inkMuted, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool strong = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: DefaultTextStyle.merge(
      style: TextStyle(
        fontSize: strong ? 18 : 15,
        fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label), Text('\$$value')],
      ),
    ),
  );
}
