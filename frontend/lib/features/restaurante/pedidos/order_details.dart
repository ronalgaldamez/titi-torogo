import 'package:flutter/material.dart';

import '../../../core/app_icons.dart';
import '../../../core/theme.dart';
import '../../../models/order.dart';

/// Los platos del pedido, con la cantidad grande para leerla en la cocina.
class OrderItems extends StatelessWidget {
  const OrderItems({required this.order, super.key});
  final Order order;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final item in order.items)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.fill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${item.quantity}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 18,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '\$${item.subtotal}',
                style: const TextStyle(fontSize: 14, color: AppTheme.inkMuted),
              ),
            ],
          ),
        ),
      if (order.notes?.isNotEmpty ?? false)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.categoryTints[1],
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text: 'Nota del cliente: ',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: order.notes),
              ],
            ),
            style: const TextStyle(fontSize: 16, height: 1.4),
          ),
        ),
    ],
  );
}

/// Lo que se consulta de vez en cuando: la entrega y las cuentas.
class OrderDetails extends StatelessWidget {
  const OrderDetails({
    required this.order,
    this.items = false,
    this.pickedUp,
    super.key,
  });
  final Order order;

  /// Ya se lo llevaron: la tarjeta es solo esta línea, con los platos adentro.
  final String? pickedUp;

  /// Los platos van aquí adentro cuando la tarjeta no los muestra.
  final bool items;

  @override
  Widget build(BuildContext context) {
    final delivery = order.delivery;
    final gone = pickedUp != null;
    return ExpansionTile(
      key: PageStorageKey('restaurant-detail-${order.id}'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: AppTheme.ink,
      collapsedIconColor: AppTheme.ink,
      leading: gone
          ? Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFE3F4EA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(AppIcons.check, color: AppTheme.success),
            )
          : null,
      title: Text(
        gone ? '#${order.id}' : 'Ver detalle del pedido',
        semanticsLabel: gone ? 'Pedido ${order.id}' : null,
        style: TextStyle(
          fontSize: gone ? 19 : 15,
          fontWeight: gone ? FontWeight.w800 : FontWeight.w700,
        ),
      ),
      subtitle: gone
          ? Text(
              pickedUp!,
              style: const TextStyle(fontSize: 14, color: AppTheme.inkMuted),
            )
          : null,
      children: [
        if (items) OrderItems(order: order),
        for (final (label, amount) in [
          ('Platos', order.subtotal),
          ('Envío', order.deliveryFee),
          ('Propina al motorista', order.tipAmount),
          ('Total que paga el cliente', order.total),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Expanded(
                  child: Text(label, style: const TextStyle(fontSize: 15)),
                ),
                const SizedBox(width: 8),
                Text(
                  '\$$amount',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        if (delivery != null) ...[
          const Divider(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(AppIcons.place, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      delivery.address,
                      style: const TextStyle(fontSize: 15),
                    ),
                    if (delivery.reference?.isNotEmpty ?? false)
                      Text(
                        'Referencia: ${delivery.reference}',
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppTheme.inkMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
