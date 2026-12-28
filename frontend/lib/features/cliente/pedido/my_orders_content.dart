import 'package:flutter/material.dart';

import '../../../core/app_icons.dart';
import '../../../core/theme.dart';
import '../../../models/order.dart';
import 'order_presentation.dart';

class MyOrdersContent extends StatelessWidget {
  const MyOrdersContent({
    required this.active,
    required this.history,
    required this.filter,
    required this.onFilter,
    required this.onOpen,
    required this.onRefresh,
    super.key,
  });

  final List<Order> active;
  final List<Order> history;
  final int filter;
  final ValueChanged<int> onFilter;
  final ValueChanged<Order> onOpen;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final visibleActive = filter == 0 || filter == 1 ? active : <Order>[];
    final visibleHistory = filter == 1
        ? <Order>[]
        : history
              .where(
                (order) => switch (filter) {
                  2 => order.status == 'delivered',
                  3 =>
                    order.status == 'cancelled' || order.status == 'rejected',
                  _ => true,
                },
              )
              .toList();
    final counts = [
      active.length + history.length,
      active.length,
      history.where((order) => order.status == 'delivered').length,
      history
          .where(
            (order) =>
                order.status == 'cancelled' || order.status == 'rejected',
          )
          .length,
    ];
    final empty = active.isEmpty && history.isEmpty;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        key: const ValueKey('customer-orders-list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Mis pedidos',
                  style: TextStyle(
                    fontSize: 28,
                    height: 1.15,
                    letterSpacing: -.7,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                  ),
                ),
              ),
              IconButton(
                onPressed: onRefresh,
                tooltip: 'Actualizar',
                icon: const Icon(AppIcons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // Los filtros llegan al borde de la pantalla: se nota que siguen.
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final (index, label) in const [
                  'Todos',
                  'En curso',
                  'Completados',
                  'Cancelados',
                ].indexed) ...[
                  if (index > 0) const SizedBox(width: 8),
                  ChoiceChip(
                    key: ValueKey('order-filter-$index'),
                    label: Text('$label ${counts[index]}'),
                    selected: filter == index,
                    onSelected: (_) => onFilter(index),
                    showCheckmark: false,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    visualDensity: VisualDensity.standard,
                    backgroundColor: AppTheme.fill,
                    selectedColor: AppTheme.ink,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    labelStyle: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: filter == index ? Colors.white : AppTheme.ink,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (visibleActive.isNotEmpty) ...[
            const _SectionLabel('En curso'),
            for (final order in visibleActive)
              _ActiveOrder(order: order, onTap: () => onOpen(order)),
          ],
          if (visibleHistory.isNotEmpty) ...[
            const _SectionLabel('Anteriores'),
            for (final order in visibleHistory)
              _HistoryOrder(order: order, onTap: () => onOpen(order)),
          ],
          if (visibleActive.isEmpty && visibleHistory.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 64),
              child: Column(
                children: [
                  const Icon(
                    AppIcons.receipt,
                    size: 44,
                    color: AppTheme.inkMuted,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    empty
                        ? 'Todavía no pediste nada'
                        : 'No hay pedidos en este filtro',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    empty
                        ? 'Tus pedidos aparecerán acá cuando hagás el primero.'
                        : 'Probá otra opción para consultar tus pedidos.',
                    textAlign: TextAlign.center,
                    style: _caption,
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: empty ? onRefresh : () => onFilter(0),
                    child: Text(empty ? 'Actualizar' : 'Ver todos'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

const _caption = TextStyle(fontSize: 13, height: 1.4, color: AppTheme.inkMuted);

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 12),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 18,
        letterSpacing: -.3,
        fontWeight: FontWeight.w800,
        color: AppTheme.ink,
      ),
    ),
  );
}

class _ActiveOrder extends StatelessWidget {
  const _ActiveOrder({required this.order, required this.onTap});
  final Order order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppTheme.line, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    OrderPresentation.statusIcon(order),
                    color: AppTheme.coral,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      order.statusLabel,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.coralDeep,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('Pedido #${order.id}', style: _caption),
                ],
              ),
              const SizedBox(height: 12),
              _NameAndTotal(order: order, size: 18),
              const SizedBox(height: 4),
              Text(_itemsLabel(order), style: _caption),
              if (order.createdAt case final date?)
                Text(OrderPresentation.date(date), style: _caption),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: onTap,
                child: const Text('Ver seguimiento'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _HistoryOrder extends StatelessWidget {
  const _HistoryOrder({required this.order, required this.onTap});
  final Order order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = order.deliveredAt ?? order.cancelledAt ?? order.createdAt;
    final color = order.status == 'delivered'
        ? AppTheme.success
        : AppTheme.coralDeep;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTheme.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _NameAndTotal(order: order, size: 16),
                  const SizedBox(height: 4),
                  Text(_itemsLabel(order), style: _caption),
                  if (date != null)
                    Text(OrderPresentation.date(date), style: _caption),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        OrderPresentation.statusIcon(order),
                        size: 16,
                        color: color,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          order.statusLabel,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text('Pedido #${order.id}', style: _caption),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(AppIcons.chevronRight, color: AppTheme.inkMuted),
          ],
        ),
      ),
    );
  }
}

class _NameAndTotal extends StatelessWidget {
  const _NameAndTotal({required this.order, required this.size});
  final Order order;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: size,
      height: 1.25,
      fontWeight: FontWeight.w800,
      color: AppTheme.ink,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(order.restaurant.name, style: style)),
        const SizedBox(width: 12),
        Text('\$${order.total}', style: style),
      ],
    );
  }
}

String _itemsLabel(Order order) {
  final units =
      '${order.totalUnits} ${order.totalUnits == 1 ? 'producto' : 'productos'}';
  return order.items.length == 1
      ? '${order.items.first.quantity} ${order.items.first.name} · $units'
      : units;
}
