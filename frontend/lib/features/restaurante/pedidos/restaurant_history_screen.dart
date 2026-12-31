import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/app_icons.dart';
import '../../../core/auth_storage.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/order.dart';
import '../../cliente/pedido/order_presentation.dart';
import '../../shared/brand_widgets.dart';
import 'order_details.dart';
import 'restaurant_order_repository.dart';

class RestaurantHistoryScreen extends StatefulWidget {
  const RestaurantHistoryScreen({super.key});

  @override
  State<RestaurantHistoryScreen> createState() =>
      _RestaurantHistoryScreenState();
}

class _RestaurantHistoryScreenState extends State<RestaurantHistoryScreen> {
  final _session = Session(AuthStorage());
  String _status = 'all';
  String _period = 'week';
  RestaurantHistoryPage? _history;
  String? _error;
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({int page = 1}) async {
    final request = ++_request;
    final period = _period;
    final status = _status == 'all' ? null : _status;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = await _session.client();
      final result = await RestaurantOrderRepository(
        api,
      ).history(period: period, status: status, page: page);
      if (!mounted || request != _request) {
        return;
      }
      setState(() {
        _history = result;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted || request != _request) {
        return;
      }
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = _history;
    final ready = !_loading && _error == null && history != null;
    return Scaffold(
      appBar: formBar(
        context,
        actions: [
          IconButton(
            tooltip: 'Actualizar historial',
            onPressed: _load,
            icon: const Icon(AppIcons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () => _load(page: history?.page ?? 1),
          child: ListView(
            key: ValueKey('history-list-$_status-$_period-${history?.page}'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding:
                formSides(context) +
                EdgeInsets.only(top: isWide(context) ? 24 : 0, bottom: 24),
            children: [
              const Text(
                'Historial',
                style: TextStyle(
                  fontSize: 28,
                  letterSpacing: -.7,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final MapEntry(:key, :value) in const {
                    'today': 'Hoy',
                    'week': 'Últimos 7 días',
                    'all': 'Todo',
                  }.entries)
                    FilterPill(
                      label: value,
                      selected: _period == key,
                      onTap: () {
                        if (_period == key) return;
                        setState(() => _period = key);
                        _load();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      !ready
                          ? ''
                          : '${history.total} ${history.total == 1 ? 'pedido' : 'pedidos'}',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  DropdownButton<String>(
                    key: const ValueKey('restaurant-history-status'),
                    value: _status,
                    underline: const SizedBox.shrink(),
                    dropdownColor: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    icon: const Icon(AppIcons.chevronDown),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('Todos')),
                      DropdownMenuItem(
                        value: 'delivered',
                        child: Text('Entregados'),
                      ),
                      DropdownMenuItem(
                        value: 'rejected',
                        child: Text('Rechazados'),
                      ),
                      DropdownMenuItem(
                        value: 'cancelled',
                        child: Text('Cancelados'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null || value == _status) return;
                      setState(() => _status = value);
                      _load();
                    },
                  ),
                ],
              ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                EmptyNotice(
                  icon: AppIcons.cloudOff,
                  title: 'No pudimos cargar el historial',
                  message: _error!,
                  action: FilledButton(
                    onPressed: _load,
                    child: const Text('Reintentar'),
                  ),
                )
              else if (history!.orders.isEmpty)
                EmptyNotice(
                  icon: AppIcons.receipt,
                  title: 'Nada por aquí',
                  message: 'No hay pedidos con estos filtros.',
                  action: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _status = 'all';
                        _period = 'all';
                      });
                      _load();
                    },
                    child: const Text('Ver todo el historial'),
                  ),
                )
              else
                for (final order in history.orders) _HistoryRow(order: order),
              if (ready && history.pages > 1)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Página anterior',
                      onPressed: history.page <= 1
                          ? null
                          : () => _load(page: history.page - 1),
                      icon: const Icon(AppIcons.chevronLeft),
                    ),
                    Flexible(
                      child: Text('Página ${history.page} de ${history.pages}'),
                    ),
                    IconButton(
                      tooltip: 'Página siguiente',
                      onPressed: history.page >= history.pages
                          ? null
                          : () => _load(page: history.page + 1),
                      icon: const Icon(AppIcons.chevronRight),
                    ),
                  ],
                ),
            ],
          ),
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
    final date = order.deliveredAt ?? order.cancelledAt ?? order.createdAt;
    final delivered = order.status == 'delivered';
    const muted = TextStyle(
      fontSize: 14,
      height: 1.4,
      color: AppTheme.inkMuted,
    );
    return Container(
      key: ValueKey('history-card-${order.id}'),
      padding: const EdgeInsets.only(top: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '#${order.id}',
                      semanticsLabel: 'Pedido ${order.id}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      date == null
                          ? 'Fecha no disponible'
                          : OrderPresentation.date(date),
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
                    '\$${order.subtotal}',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: delivered ? AppTheme.ink : AppTheme.inkMuted,
                      decoration: delivered ? null : TextDecoration.lineThrough,
                    ),
                  ),
                  Text(
                    order.statusLabel,
                    style: muted.copyWith(
                      fontWeight: FontWeight.w700,
                      color: delivered ? AppTheme.success : AppTheme.coralDeep,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (order.cancellationReason != null)
            Text(order.cancellationReason!, style: muted),
          OrderDetails(order: order, items: true),
        ],
      ),
    );
  }
}
