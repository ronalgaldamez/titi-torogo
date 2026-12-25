import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/phone.dart';
import '../../core/theme.dart';
import '../../core/widgets/torogo_map.dart';
import '../../models/order.dart';

const _caption = TextStyle(fontSize: 14, height: 1.4, color: AppTheme.inkMuted);
const courierPanelCaption = TextStyle(
  fontSize: 14,
  height: 1.4,
  color: Color(0xFFC3D0D5),
);
const _green = Color(0xFF23A25D);

/// Fondo suave de lo que no se puede pasar por alto: la referencia y el cobro.
final _notice = BoxDecoration(
  color: AppTheme.categoryTints[1],
  borderRadius: BorderRadius.circular(14),
);

/// El cuadro marino de la disponibilidad y las ganancias.
class CourierPanel extends StatelessWidget {
  const CourierPanel({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: AppTheme.brandNavy,
      borderRadius: BorderRadius.circular(22),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: Colors.white),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class CourierAmount extends StatelessWidget {
  const CourierAmount(this.amount, {super.key});
  final String amount;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      '\$$amount',
      style: const TextStyle(
        fontSize: 38,
        height: 1.2,
        letterSpacing: -1.2,
        fontWeight: FontWeight.w800,
        color: AppTheme.brandYellow,
      ),
    ),
  );
}

/// El estado del GPS y, si está detenido, cómo activarlo.
class CourierGpsLabel extends StatelessWidget {
  const CourierGpsLabel({
    required this.message,
    required this.onStart,
    this.style = courierPanelCaption,
    super.key,
  });
  final String message;

  /// Null = el GPS ya está corriendo.
  final VoidCallback? onStart;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    // Al detenerse, el rastreador conserva su último mensaje.
    final wasActive = message.startsWith('GPS activo');
    final active = wasActive && onStart == null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.circle,
          size: 9,
          color: active ? _green : AppTheme.brandYellow,
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            active
                ? 'GPS activo'
                : wasActive
                ? 'GPS detenido'
                : message,
            style: style,
          ),
        ),
        if (onStart != null)
          IconButton(
            tooltip: 'Activar seguimiento GPS',
            color: style.color,
            icon: const Icon(Icons.my_location_rounded),
            onPressed: onStart,
          ),
      ],
    );
  }
}

/// Disponibilidad, GPS y lo ganado hoy.
class CourierStatusCard extends StatelessWidget {
  const CourierStatusCard({
    required this.available,
    required this.onChanged,
    required this.gps,
    required this.summary,
    required this.error,
    required this.onHistory,
    super.key,
  });
  final bool available;
  final ValueChanged<bool>? onChanged;
  final Widget? gps;
  final Map<String, dynamic>? summary;
  final String? error;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final deliveries = summary?['deliveries'] as int? ?? 0;
    return CourierPanel(
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    available ? 'Disponible' : 'No disponible',
                    style: const TextStyle(
                      fontSize: 22,
                      letterSpacing: -.4,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (gps != null)
                    gps!
                  else if (!available)
                    const Text(
                      'Activate para ver pedidos cerca.',
                      style: courierPanelCaption,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Semantics(
              label: 'Disponible para repartir',
              child: Transform.scale(
                scale: 1.2,
                child: Switch(
                  value: available,
                  onChanged: onChanged,
                  activeTrackColor: _green,
                  activeThumbColor: Colors.white,
                  inactiveTrackColor: const Color(0xFF3C5B67),
                  inactiveThumbColor: Colors.white,
                  trackOutlineColor: const WidgetStatePropertyAll(
                    Colors.transparent,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (gps != null) ...[
          const SizedBox(height: 6),
          const Text(
            'Usamos tu ubicación mientras estás disponible o en una entrega. Solo la ve el cliente de tu pedido.',
            style: courierPanelCaption,
          ),
        ],
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: Divider(color: Color(0xFF2B4C59)),
        ),
        const Text('Tu ganancia de hoy', style: courierPanelCaption),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: error != null
                  ? Semantics(
                      liveRegion: true,
                      child: Text(error!, style: const TextStyle(fontSize: 15)),
                    )
                  : CourierAmount(summary?['earnings']?.toString() ?? '0.00'),
            ),
            const SizedBox(width: 12),
            TextButton.icon(
              onPressed: onHistory,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 48),
              ),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.chevron_right_rounded, size: 22),
              label: Text(
                error != null
                    ? 'Ver historial'
                    : deliveries == 1
                    ? '1 entrega'
                    : '$deliveries entregas',
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Un pedido disponible: primero cuánto gana, que es lo que lo hace decidir.
class CourierAvailableCard extends StatelessWidget {
  const CourierAvailableCard({
    required this.order,
    required this.onTake,
    super.key,
  });
  final Order order;
  final VoidCallback? onTake;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      border: Border.all(color: AppTheme.line, width: 1.5),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Ganás', style: _caption),
                  FittedBox(
                    child: Text(
                      '\$${order.courierEarnings}',
                      style: const TextStyle(
                        fontSize: 34,
                        height: 1.15,
                        letterSpacing: -1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (order.distanceKm case final distance?) ...[
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.fill,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.place_outlined, size: 17),
                    const SizedBox(width: 5),
                    Text(
                      'a ${distance.toStringAsFixed(1)} km',
                      semanticsLabel:
                          'El restaurante está a ${distance.toStringAsFixed(1)} kilómetros',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.categoryTints[0],
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.storefront_outlined, size: 23),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    order.restaurant.name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${order.totalUnits} ${order.totalUnits == 1 ? 'plato' : 'platos'}'
                    ' · cobrás \$${order.total} en efectivo',
                    style: _caption,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: onTake,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(58),
            textStyle: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: const Text('Tomar pedido'),
        ),
      ],
    ),
  );
}

/// El pedido que el motorista lleva encima: mapa, destino y cuánto cobrar.
class CourierDelivery extends StatelessWidget {
  const CourierDelivery({
    required this.order,
    required this.onNavigate,
    required this.controls,
    super.key,
  });
  final Order order;
  final VoidCallback? onNavigate;

  /// GPS y actualizar, sobre el mapa.
  final Widget? controls;

  static const _mapHeight = 270.0;

  @override
  Widget build(BuildContext context) {
    final delivering = order.status == 'picked_up';
    final delivery = order.delivery!;
    final reference = delivery.reference;
    final phone = order.customerPhone;
    return Stack(
      children: [
        TorogoMap(
          key: ValueKey('${order.id}-${order.status}'),
          points: [
            MapPoint(
              latitude: order.restaurant.latitude,
              longitude: order.restaurant.longitude,
              icon: Icons.storefront_rounded,
              color: delivering ? AppTheme.inkMuted : AppTheme.coral,
            ),
            MapPoint(
              latitude: delivery.latitude,
              longitude: delivery.longitude,
              icon: Icons.home_rounded,
              color: delivering ? AppTheme.coral : AppTheme.inkMuted,
            ),
          ],
          fitPoints: true,
          height: _mapHeight,
          radius: 0,
          inset: const EdgeInsets.only(top: 60, bottom: 24),
        ),
        if (controls != null)
          Positioned(top: 12, left: 16, right: 16, child: controls!),
        Container(
          margin: const EdgeInsets.only(top: _mapHeight - 24),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Steps(delivering: delivering),
              const SizedBox(height: 18),
              Text(
                'Pedido #${order.id} · ${delivering ? 'Entregar en' : 'Recoger en'}',
                style: _caption,
              ),
              const SizedBox(height: 4),
              Text(
                delivering ? delivery.address : order.restaurant.name,
                style: const TextStyle(
                  fontSize: 25,
                  height: 1.2,
                  letterSpacing: -.6,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (!delivering) ...[
                const SizedBox(height: 4),
                Text(
                  order.restaurant.address,
                  style: const TextStyle(fontSize: 16, height: 1.4),
                ),
                const SizedBox(height: 8),
                Text(
                  'Después lo llevás a ${delivery.address}',
                  style: _caption,
                ),
              ] else if (reference != null && reference.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: _notice,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                          text: 'Referencia: ',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: reference),
                      ],
                    ),
                    style: const TextStyle(fontSize: 16, height: 1.4),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onNavigate,
                icon: const Icon(Icons.near_me_outlined, size: 21),
                label: const Text('Cómo llegar'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.ink,
                  minimumSize: const Size.fromHeight(54),
                ),
              ),
              if (phone != null && phone.isNotEmpty) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => callPhone(context, phone),
                  icon: const Icon(Icons.call_outlined, size: 21),
                  label: const Text('Llamar al cliente'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                ),
              ] else if (delivering) ...[
                const SizedBox(height: 10),
                const Text(
                  'Este cliente no dejó teléfono.',
                  textAlign: TextAlign.center,
                  style: _caption,
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border.all(color: AppTheme.line, width: 1.5),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 16,
                  runSpacing: 10,
                  children: [
                    _Money(
                      label: 'Cobrá en efectivo',
                      amount: order.total,
                      size: 32,
                    ),
                    _Money(
                      label: 'Tu ganancia',
                      amount: order.courierEarnings,
                      size: 21,
                      color: AppTheme.success,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Money extends StatelessWidget {
  const _Money({
    required this.label,
    required this.amount,
    required this.size,
    this.color,
  });
  final String label;
  final String amount;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: _caption),
      Text(
        '\$$amount',
        style: TextStyle(
          fontSize: size,
          height: 1.2,
          letterSpacing: -.8,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    ],
  );
}

class _Steps extends StatelessWidget {
  const _Steps({required this.delivering});
  final bool delivering;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (label, color, current) in [
        (
          delivering ? '1. Recogido' : '1. Recoger',
          delivering ? AppTheme.ink : AppTheme.coral,
          !delivering,
        ),
        (
          '2. Entregar',
          delivering ? AppTheme.coral : AppTheme.line,
          delivering,
        ),
      ]) ...[
        if (label.startsWith('2')) const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 6,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: current ? AppTheme.ink : AppTheme.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}

/// Pide el PIN de recogida o de entrega. Devuelve los 6 dígitos, o null.
class CourierPinSheet extends StatefulWidget {
  const CourierPinSheet({
    required this.order,
    required this.pickingUp,
    super.key,
  });
  final Order order;
  final bool pickingUp;

  @override
  State<CourierPinSheet> createState() => _CourierPinSheetState();
}

class _CourierPinSheetState extends State<CourierPinSheet> {
  String _pin = '';

  void _submit() {
    if (_pin.length == 6) Navigator.pop(context, _pin);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        28,
        20,
        12 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.pickingUp) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: _notice,
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Primero cobrá en efectivo',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '\$${widget.order.total}',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
          Text(
            widget.pickingUp
                ? 'Pedile el PIN al restaurante'
                : 'Pedile el PIN al cliente',
            style: const TextStyle(
              fontSize: 25,
              height: 1.2,
              letterSpacing: -.6,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Son 6 números. Los ve en su app, en el pedido #${widget.order.id}.',
            style: _caption.copyWith(fontSize: 16),
          ),
          const SizedBox(height: 18),
          // Los cuadros solo dibujan: se escribe en un campo transparente encima.
          Stack(
            children: [
              ExcludeSemantics(
                child: Row(
                  children: [
                    for (var i = 0; i < 6; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          height: 60,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppTheme.fill,
                            borderRadius: BorderRadius.circular(14),
                            border: i == _pin.length
                                ? Border.all(color: AppTheme.ink, width: 2)
                                : null,
                          ),
                          child: FittedBox(
                            child: Text(
                              i < _pin.length ? _pin[i] : '',
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned.fill(
                child: Semantics(
                  label: 'PIN de 6 dígitos',
                  child: TextField(
                    autofocus: true,
                    expands: true,
                    maxLines: null,
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    showCursor: false,
                    enableInteractiveSelection: false,
                    style: const TextStyle(color: Colors.transparent),
                    decoration: const InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      counterText: '',
                    ),
                    onChanged: (value) => setState(() => _pin = value),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _pin.length == 6 ? _submit : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(58),
            ),
            child: Text(
              widget.pickingUp ? 'Confirmar recogida' : 'Confirmar entrega',
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: const Text('Todavía no', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    ),
  );
}

/// Aviso centrado: una lista vacía o un error.
class CourierEmpty extends StatelessWidget {
  const CourierEmpty({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    super.key,
  });
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(
            color: AppTheme.fill,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 32),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(message, textAlign: TextAlign.center, style: _caption),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}
