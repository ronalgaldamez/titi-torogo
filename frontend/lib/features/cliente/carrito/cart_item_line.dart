import 'package:flutter/material.dart';

import '../../../core/app_icons.dart';
import '../../../core/theme.dart';
import '../checkout_appearance.dart';
import 'cart.dart';

/// Un plato del pedido con sus botones de cantidad. Quitar la ultima unidad
/// saca el plato.
class CartItemLine extends StatelessWidget {
  const CartItemLine({
    required this.item,
    this.onDecrease,
    this.onIncrease,
    super.key,
  });

  final CartItem item;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: AppTheme.line)),
    ),
    child: Row(
      children: [
        CheckoutThumbnail(item.product.imageUrl),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.product.name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (item.quantity > 1)
                Text(
                  '\$${item.product.price} c/u',
                  style: const TextStyle(
                    color: AppTheme.inkMuted,
                    fontSize: 13,
                  ),
                ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      '\$${item.subtotal}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppTheme.fill,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _step(
                            'Quitar una unidad de ${item.product.name}',
                            AppIcons.remove,
                            onDecrease,
                          ),
                          Text(
                            '${item.quantity}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          _step(
                            'Agregar una unidad de ${item.product.name}',
                            AppIcons.add,
                            onIncrease,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _step(String tooltip, IconData icon, VoidCallback? onPressed) =>
      IconButton(
        tooltip: tooltip,
        style: IconButton.styleFrom(minimumSize: const Size.square(48)),
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
      );
}
