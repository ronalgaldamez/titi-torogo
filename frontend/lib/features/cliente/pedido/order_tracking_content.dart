import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_icons.dart';
import '../../../core/theme.dart';
import '../../../models/order.dart';
import '../../shared/brand_widgets.dart';
import '../../shared/help_screen.dart';
import 'order_presentation.dart';

const _caption = TextStyle(fontSize: 13, height: 1.4, color: AppTheme.inkMuted);
const _rowTitle = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w700,
  color: AppTheme.ink,
);

/// Los datos del pedido: en la hoja sobre el mapa si sigue activo, o en una
/// pantalla normal si ya se cerró.
class OrderTrackingContent extends StatelessWidget {
  const OrderTrackingContent({
    required this.order,
    required this.cancelling,
    required this.onCancel,
    required this.onChat,
    required this.closedMap,
    this.arrival,
    super.key,
  });

  final Order order;

  /// La última hora de llegada: se afina con cada ubicación del motorista.
  final OrderArrival? arrival;
  final bool cancelling;
  final VoidCallback onCancel;
  final VoidCallback onChat;

  /// Solo se muestra en pedidos cerrados: en los activos el mapa va arriba.
  final Widget closedMap;

  @override
  Widget build(BuildContext context) {
    final closed = order.status == 'cancelled' || order.status == 'rejected';
    final cash = order.paymentMethod == 'cash';
    final deliveryPin = order.deliveryPin;
    final delivery = order.delivery;
    final notes = order.notes;
    final eta = OrderPresentation.arrival(arrival, DateTime.now());
    const headline = TextStyle(
      fontSize: 28,
      height: 1.15,
      letterSpacing: -.7,
      fontWeight: FontWeight.w800,
      color: AppTheme.ink,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pedido #${order.id} · ${eta == null ? order.restaurant.name : OrderPresentation.headline(order)}',
          style: _caption.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        if (eta == null) ...[
          Text(OrderPresentation.headline(order), style: headline),
          const SizedBox(height: 6),
          Text(
            _stateLine(order),
            key: const ValueKey('order-current-status'),
            style: _caption,
          ),
        ] else
          // Con letra grande la hora baja a otra línea en vez de cortarse.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(eta.wait, style: headline.copyWith(fontSize: 32)),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  eta.clock,
                  style: _caption.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        if (!closed) ...[
          const SizedBox(height: 18),
          _StageProgress(status: order.status),
        ],
        if (order.acceptanceDeadlineLabel case final label?) ...[
          const SizedBox(height: 14),
          Text(
            label,
            style: _caption.copyWith(
              color: AppTheme.warning,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        if (closed) ...[
          const SizedBox(height: 18),
          _Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  order.status == 'rejected'
                      ? 'El restaurante no pudo con este pedido.'
                      : order.cancellationReason ?? 'Este pedido se canceló.',
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
                if (cash) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'No tenés que pagar este pedido.',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.success,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (order.isLookingForCourier) ...[
          const SizedBox(height: 18),
          _Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Seguimos buscando motorista', style: _rowTitle),
                const SizedBox(height: 4),
                Text(
                  order.canBeCancelledByCustomer
                      ? 'Está tardando más de lo normal. Podés seguir esperando o cancelar sin pagar.'
                      : 'Tu comida está lista. Si nadie la toma pronto, vas a poder cancelar sin pagar.',
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
              ],
            ),
          ),
        ],
        if (order.canBeCancelledByCustomer) ...[
          const SizedBox(height: 18),
          OutlinedButton(
            onPressed: cancelling ? null : onCancel,
            child: Text(cancelling ? 'Procesando…' : 'Cancelar pedido'),
          ),
        ],
        if (order.courier case final courier?) ...[
          const SizedBox(height: 20),
          _CourierCard(courier: courier, order: order, onChat: onChat),
        ],
        if (deliveryPin != null) ...[
          const SizedBox(height: 14),
          _DeliveryPin(pin: deliveryPin),
        ],
        const SizedBox(height: 20),
        const Divider(),
        _Disclosure(
          title: 'Detalle del pedido',
          subtitle:
              '${order.restaurant.name} · '
              '${order.totalUnits == 1 ? '1 producto' : '${order.totalUnits} productos'}',
          children: [
            for (final item in order.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${item.quantity}×', style: _rowTitle),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item.name,
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '\$${item.subtotal}',
                      style: const TextStyle(fontSize: 15),
                    ),
                  ],
                ),
              ),
            if (notes != null && notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('Nota para la cocina: $notes', style: _caption),
              ),
            _SummaryRow('Productos', order.subtotal),
            _SummaryRow('Envío', order.deliveryFee),
            _SummaryRow('Propina', order.tipAmount),
          ],
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      closed ? 'Total original' : 'Total del pedido',
                      style: _rowTitle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      closed
                          ? 'Conservado en tu historial'
                          : !cash
                          ? 'Pago: ${order.paymentMethod}'
                          : order.status == 'delivered'
                          ? 'Pagaste en efectivo'
                          : order.change == null
                          ? 'Pagás en efectivo al recibir'
                          : 'Pagás con \$${order.cashWith}. Te traen \$${order.change} de vuelto.',
                      style: _caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '\$${order.total}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        if (delivery != null) ...[
          _Disclosure(
            title: 'Entrega',
            subtitle: delivery.address,
            children: [
              Text(
                delivery.address,
                style: const TextStyle(fontSize: 15, height: 1.4),
              ),
              if (delivery.reference case final reference?
                  when reference.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(reference, style: _caption),
              ],
              if (!order.isActive) ...[const SizedBox(height: 14), closedMap],
            ],
          ),
          const Divider(),
        ],
        _Disclosure(
          title: 'Recorrido del pedido',
          subtitle: 'La hora de cada paso',
          children: [_Timeline(order: order)],
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Expanded(
                child: Text('¿Problemas con tu pedido?', style: _rowTitle),
              ),
              const SizedBox(width: 12),
              TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => HelpScreen(orderId: order.id),
                  ),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.coralDeep,
                  padding: EdgeInsets.zero,
                ),
                child: const Text('Pedir ayuda'),
              ),
            ],
          ),
        ),
        if (order.isActive &&
            order.status != 'pending' &&
            !order.isLookingForCourier) ...[
          const Divider(),
          const SizedBox(height: 16),
          const Text(
            'El restaurante ya aceptó tu pedido. Ya no podés cancelarlo desde la app.',
            style: _caption,
          ),
        ],
      ],
    );
  }

  String _stateLine(Order order) {
    final date = switch (order.status) {
      'pending' => order.createdAt,
      'accepted' => order.acceptedAt,
      'ready' => order.readyAt,
      'picked_up' => order.pickedUpAt,
      'delivered' => order.deliveredAt,
      'cancelled' || 'rejected' => order.cancelledAt,
      _ => null,
    };
    return '${order.statusLabel}${date == null ? '' : ' · ${OrderPresentation.date(date)}'}';
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppTheme.fill,
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );
}

class _StageProgress extends StatelessWidget {
  const _StageProgress({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final cooking = status == 'accepted' || status == 'preparing';
    final labels = [
      'Recibido',
      cooking ? 'Preparando' : 'Preparado',
      'En camino',
      'Entregado',
    ];
    final current = switch (status) {
      'accepted' || 'preparing' || 'ready' => 1,
      'picked_up' => 2,
      'delivered' => 3,
      _ => 0,
    };
    return Semantics(
      label: 'Paso ${current + 1} de 4: ${labels[current]}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: i > current
                          ? AppTheme.line
                          : i == current && status != 'delivered'
                          ? AppTheme.coral
                          : AppTheme.ink,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[i],
                      style: TextStyle(
                        fontSize: 12,
                        color: i == current ? AppTheme.ink : AppTheme.inkMuted,
                        fontWeight: i == current
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CourierCard extends StatelessWidget {
  const _CourierCard({
    required this.courier,
    required this.order,
    required this.onChat,
  });
  final OrderCourier courier;
  final Order order;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final initials = courier.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.characters.first.toUpperCase())
        .join();
    final chat = order.isActive ? 'Escribir' : 'Ver chat';
    // Con letra grande en un teléfono angosto, el nombre se partía a la mitad.
    final tight =
        MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) <
        300;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: AppTheme.line, width: 1.5),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 24,
              backgroundColor: AppTheme.fill,
              child: Text(
                initials,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(courier.name, style: _rowTitle.copyWith(fontSize: 16)),
                const SizedBox(height: 2),
                Text(
                  courier.vehicle == null
                      ? 'Tu motorista'
                      : 'Tu motorista · ${courier.vehicle}',
                  style: _caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          UnreadBadge(
            count: order.unreadMessages,
            child: FilledButton(
              onPressed: onChat,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.ink,
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontFamily: AppTheme.font,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: tight
                  ? Icon(AppIcons.chat, size: 20, semanticLabel: chat)
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        const Icon(AppIcons.chat, size: 18),
                        Text(chat),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeliveryPin extends StatelessWidget {
  const _DeliveryPin({required this.pin});
  final String pin;

  @override
  Widget build(BuildContext context) => _Box(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Text('PIN de entrega', style: _rowTitle)),
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: pin));
                if (!context.mounted) return;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('PIN copiado')));
              },
              icon: const Icon(AppIcons.copy, size: 16),
              label: const Text('Copiar'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Semantics(
          label: 'PIN ${pin.split('').join(' ')}',
          excludeSemantics: true,
          child: Row(
            children: [
              for (var i = 0; i < pin.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      pin[i],
                      key: ValueKey('delivery-pin-$i'),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Dáselo al motorista solo cuando tengas tu pedido en la mano.',
          style: _caption,
        ),
      ],
    ),
  );
}

class _Disclosure extends StatelessWidget {
  const _Disclosure({
    required this.title,
    required this.subtitle,
    required this.children,
  });
  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: PageStorageKey('customer-order-section-$title'),
    tilePadding: const EdgeInsets.symmetric(vertical: 4),
    childrenPadding: const EdgeInsets.only(top: 4, bottom: 16),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    shape: const Border(),
    collapsedShape: const Border(),
    iconColor: AppTheme.ink,
    collapsedIconColor: AppTheme.inkMuted,
    title: Text(title, style: _rowTitle),
    subtitle: Text(
      subtitle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _caption,
    ),
    children: children,
  );
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(label, style: _caption)),
        Text('\$$value', style: _caption),
      ],
    ),
  );
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final closed = order.status == 'cancelled' || order.status == 'rejected';
    final steps = <({String label, DateTime? date})>[
      (label: 'Pedido hecho', date: order.createdAt),
      if (!closed || order.acceptedAt != null)
        (label: 'El restaurante lo aceptó', date: order.acceptedAt),
      if (!closed || order.readyAt != null)
        (label: 'Listo para recoger', date: order.readyAt),
      if (!closed || order.pickedUpAt != null)
        (label: 'En camino', date: order.pickedUpAt),
      if (!closed) (label: 'Entregado', date: order.deliveredAt),
      if (closed) (label: order.statusLabel, date: order.cancelledAt),
    ];
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _TimelineStep(
            index: i,
            label: steps[i].label,
            date: steps[i].date,
            last: i == steps.length - 1,
            failed: closed && i == steps.length - 1,
          ),
      ],
    );
  }
}

class _TimelineStep extends StatelessWidget {
  const _TimelineStep({
    required this.index,
    required this.label,
    required this.date,
    required this.last,
    required this.failed,
  });
  final int index;
  final String label;
  final DateTime? date;
  final bool last;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final date = this.date;
    final done = date != null || failed;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: failed
                      ? AppTheme.coralDeep
                      : done
                      ? AppTheme.ink
                      : AppTheme.fill,
                  shape: BoxShape.circle,
                ),
                child: done
                    ? Icon(
                        failed ? AppIcons.close : AppIcons.check,
                        size: 14,
                        color: Colors.white,
                      )
                    : null,
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    color: AppTheme.line,
                    margin: const EdgeInsets.symmetric(vertical: 3),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    key: ValueKey('order-milestone-$index'),
                    style: TextStyle(
                      fontSize: 15,
                      color: done ? AppTheme.ink : AppTheme.inkMuted,
                    ),
                  ),
                  if (date != null)
                    Text(OrderPresentation.date(date), style: _caption),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
