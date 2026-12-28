import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/app_icons.dart';
import '../../../core/auth_storage.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../cliente/pedido/order_presentation.dart';
import '../../shared/chat/order_chat_screen.dart';
import '../../shared/brand_widgets.dart';
import 'courier_history_header.dart';
import '../../../models/order.dart';
import 'courier_order_repository.dart';

String historyDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

class CourierHistoryScreen extends StatefulWidget {
  const CourierHistoryScreen({this.embedded = false, super.key});

  final bool embedded;

  @override
  State<CourierHistoryScreen> createState() => _CourierHistoryScreenState();
}

class _CourierHistoryScreenState extends State<CourierHistoryScreen> {
  final Session _session = Session(AuthStorage());
  String _period = 'today';
  String _status = 'all';
  List<Order> _orders = <Order>[];
  Map<String, dynamic>? _summary;
  String? _range;
  int? _next;
  int _version = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    if (more && (_loading || _next == null)) {
      return;
    }
    final int version = ++_version;
    final int page = more ? _next! : 1;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) {
        _orders = <Order>[];
        _summary = null;
        _range = null;
        _next = null;
      }
    });
    try {
      final ApiClient api = await _session.client();
      final Map<String, dynamic> data = await CourierOrderRepository(
        api,
      ).loadHistory(period: _period, status: _status, page: page);
      if (!mounted || version != _version) {
        return;
      }
      final List<Order> orders = (data['orders'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(Order.fromJson)
          .toList();
      setState(() {
        _orders = more ? <Order>[..._orders, ...orders] : orders;
        _summary = data['summary'] as Map<String, dynamic>;
        // Un solo día se escribe una vez.
        _range = {
          for (final day in ['from', 'to'])
            historyDate(DateTime.parse(data[day] as String)),
        }.join(' – ');
        _next = data['next_page'] as int?;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted || version != _version) {
        return;
      }
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.embedded ? null : AppBar(),
      body: SafeArea(
        top: !widget.embedded,
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                  itemCount: _orders.length + 2,
                  itemBuilder: (BuildContext context, int index) {
                    if (index == 0) {
                      return CourierHistoryHeader(
                        period: _period,
                        status: _status,
                        summary: _summary,
                        range: _range,
                        onPeriod: (value) {
                          setState(() => _period = value);
                          _load();
                        },
                        onStatus: (value) {
                          setState(() => _status = value);
                          _load();
                        },
                      );
                    }
                    if (index == _orders.length + 1) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.lg,
                        ),
                        child: Column(
                          children: <Widget>[
                            if (_loading)
                              const CircularProgressIndicator()
                            else if (_error != null) ...<Widget>[
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    _load(more: _orders.isNotEmpty),
                                child: const Text('Reintentar'),
                              ),
                            ] else if (_orders.isEmpty)
                              EmptyNotice(
                                icon: AppIcons.route,
                                title: 'Acá queda tu recorrido.',
                                message: _status == 'cancelled'
                                    ? 'No tenés pedidos cancelados en este período.'
                                    : _status == 'delivered'
                                    ? 'No completaste entregas en este período.'
                                    : 'Todavía no tenés pedidos cerrados en este período.',
                              )
                            else if (_next != null)
                              OutlinedButton(
                                onPressed: () => _load(more: true),
                                child: const Text('Ver más'),
                              ),
                          ],
                        ),
                      );
                    }
                    final Order order = _orders[index - 1];
                    return _HistoryRow(order: order);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final date = order.deliveredAt ?? order.cancelledAt;
    final delivered = order.status == 'delivered';
    const muted = TextStyle(fontSize: 14, color: AppTheme.inkMuted);
    return InkWell(
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => _HistoryDetail(order: order)),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTheme.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    order.restaurant.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '#${order.id} · ${date == null ? 'Sin hora registrada' : OrderPresentation.date(date)}',
                    style: muted,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  delivered ? '\$${order.courierEarnings}' : 'Sin comisión',
                  style: TextStyle(
                    fontSize: delivered ? 18 : 15,
                    fontWeight: delivered ? FontWeight.w800 : FontWeight.w600,
                    color: delivered ? AppTheme.ink : AppTheme.inkMuted,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  !delivered
                      ? order.statusLabel
                      : order.tipAmount == '0.00'
                      ? 'Sin propina'
                      : '\$${order.tipAmount} propina',
                  style: muted,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryDetail extends StatelessWidget {
  const _HistoryDetail({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final Map<String, DateTime?> times = <String, DateTime?>{
      'Pedido creado': order.createdAt,
      'Aceptado por el restaurante': order.acceptedAt,
      'Listo para recoger': order.readyAt,
      'Recogido': order.pickedUpAt,
      'Entregado': order.deliveredAt,
      'Cancelado': order.cancelledAt,
    };
    final TextTheme text = Theme.of(context).textTheme;
    final events = times.entries.where((entry) => entry.value != null).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Pedido #${order.id}',
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: <Widget>[
            Text(
              order.restaurant.name,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              order.statusLabel,
              style: text.bodyMedium?.copyWith(
                color: order.status == 'cancelled'
                    ? AppTheme.coralDeep
                    : AppTheme.success,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _HistoryCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Tu ganancia',
                    style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    order.status == 'delivered'
                        ? '\$${order.courierEarnings}'
                        : 'Sin comisión por este pedido',
                    style:
                        (order.status == 'delivered'
                                ? text.headlineLarge
                                : text.titleMedium)
                            ?.copyWith(
                              color: AppTheme.success,
                              fontWeight: FontWeight.w800,
                            ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (order.status == 'delivered')
                    Text(
                      'Entrega: \$${order.courierFee} · Propina: \$${order.tipAmount}',
                      style: text.bodySmall,
                    ),
                  const Divider(height: 1),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    order.status == 'delivered'
                        ? 'Total cobrado al cliente: \$${order.total}'
                        : 'Total del pedido: \$${order.total} · Cancelado',
                    style: text.bodyMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      OrderChatScreen(orderId: order.id, isCourier: true),
                ),
              ),
              icon: const Icon(AppIcons.chat, size: 20),
              label: const Text('Ver chat'),
            ),
            const SizedBox(height: AppSpacing.lg),
            _HistoryCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Productos',
                    style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (order.items.isEmpty)
                    const Text('No hay platos registrados.'),
                  for (final item in order.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.sm,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${item.quantity} × ${item.name}',
                              style: text.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Text('\$${item.subtotal}', style: text.bodyMedium),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _HistoryCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Recorrido del pedido',
                    style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  for (int index = 0; index < events.length; index++)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          SizedBox(
                            width: AppSpacing.md,
                            child: Column(
                              children: <Widget>[
                                const SizedBox(height: AppSpacing.xs),
                                Icon(
                                  Icons.circle,
                                  size: AppSpacing.sm,
                                  color: events[index].key == 'Cancelado'
                                      ? AppTheme.coralDeep
                                      : AppTheme.success,
                                ),
                                if (index < events.length - 1)
                                  Expanded(
                                    child: Container(
                                      width: 1,
                                      color: Theme.of(context).dividerColor,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.md,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    events[index].key,
                                    style: text.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    OrderPresentation.date(
                                      events[index].value!,
                                    ),
                                    style: text.bodySmall,
                                  ),
                                ],
                              ),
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
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      border: Border.all(color: AppTheme.line, width: 1.5),
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );
}
