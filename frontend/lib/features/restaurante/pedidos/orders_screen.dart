import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/app_icons.dart';
import '../../../core/auth_storage.dart';
import '../../../core/notifications.dart';
import '../../../core/order_sound.dart';
import '../../../core/realtime.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/order.dart';
import '../../../models/order_item.dart';
import '../../../models/restaurant.dart';
import '../../cliente/pedido/order_presentation.dart';
import '../../shared/brand_widgets.dart';
import '../local_web.dart';
import 'order_details.dart';
import 'restaurant_order_repository.dart';
import 'restaurant_history_screen.dart';

/// Los pedidos del restaurante.
///
/// Es la pantalla de "Gestion de Pedidos" del AGENDS. Muestra los que estan EN
/// CURSO, por etapa, y da los botones para avanzarlos.
///
/// La lista se actualiza SOLA cuando entra o se mueve un pedido: el backend
/// avisa por el canal de tiempo real del restaurante (ver core/realtime.dart).
/// La consulta periódica recupera los avisos perdidos mientras la app está abierta.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({
    this.restaurant,
    this.onStatus,
    this.onNewOrders,
    super.key,
  });

  /// Lo último que cargó «Mi local». Null = todavía no se sabe.
  final Restaurant? restaurant;

  /// Lleva a «Mi local», donde se abre y se cierra.
  final VoidCallback? onStatus;

  /// Cuántos esperan respuesta, cada vez que se cargan.
  final ValueChanged<int>? onNewOrders;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

/// El paso que le toca a un pedido: a que estado va y como se llama el boton.
class _Action {
  const _Action({required this.status, required this.label});

  final String status;
  final String label;
}

class _OrdersScreenState extends State<OrdersScreen>
    with WidgetsBindingObserver {
  final Session _session = Session(AuthStorage());

  List<Order> _orders = <Order>[];
  int _stage = 0;
  static const _stages = ['Nuevos', 'En cocina', 'Listos'];
  static int _stageOf(Order order) => switch (order.status) {
    'pending' => 0,
    'accepted' || 'preparing' => 1,
    _ => 2,
  };

  String? _error;
  bool _loading = true;
  Timer? _refreshTimer;
  Future<void>? _refresh;
  bool? _queuedSilent;

  /// El restaurante de la sesion. Null hasta que la primera carga lo traiga
  /// (viene en la misma respuesta de la lista).
  int? _restaurantId;

  /// La escucha del tiempo real de la cocina. Null = no se pudo abrir.
  RealtimeWatch? _watch;
  bool _startingRealtime = false;

  StreamSubscription<Map<String, dynamic>>? _liveSub;
  StreamSubscription<bool>? _connectedSub;

  /// La última consulta no llegó al servidor: la lista puede estar vieja.
  bool _offline = false;

  /// Acción que se está guardando para cada pedido.
  ///
  /// Mientras uno esta aca, sus botones quedan bloqueados. Sin esto, tocar
  /// "Aceptar" dos veces manda dos peticiones y la segunda da 422 — un error
  /// que el restaurante no cometio.
  final Map<int, String> _saving = <int, String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      // En la computadora la ventana puede estar detrás de otra: se sigue mirando.
      if (kIsWeb ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_load(silent: true));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_load(silent: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _liveSub?.cancel();
    _connectedSub?.cancel();
    OrderSound.instance.ring(false);

    // Cerrar la escucha NO es opcional: si no, el telefono quedaria suscrito al
    // canal del restaurante y el backend seguiria mandando eventos a una
    // pantalla que ya nadie esta mirando.
    _watch?.close();

    super.dispose();
  }

  /// Carga la lista de pedidos.
  ///
  /// [silent] es para cuando la recarga la PIDIO el tiempo real: ahi no se
  /// muestran el circulito ni el cartel de error. Si el aviso llega y el
  /// telefono justo se quedo sin datos, la pantalla se queda con lo que ya
  /// tenia: algo viejo a la vista es mejor que una pantalla vacia.
  Future<void> _load({bool silent = false}) {
    // Una consulta por vez. Si llegó otro aviso, se vuelve a consultar.
    _queuedSilent = (_queuedSilent ?? true) && silent;
    return _refresh ??= _refreshOrders();
  }

  Future<void> _refreshOrders() async {
    try {
      while (mounted && _queuedSilent != null) {
        final silent = _queuedSilent!;
        _queuedSilent = null;
        await _fetchOrders(silent: silent);
      }
    } finally {
      _refresh = null;
    }
  }

  Future<void> _fetchOrders({required bool silent}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final ApiClient api = await _session.client();
      final RestaurantOrders data = await RestaurantOrderRepository(api).load();

      if (!mounted) {
        return;
      }

      if (_restaurantId != null) {
        final knownIds = _orders.map((order) => order.id).toSet();
        for (final order in data.orders) {
          if (order.status == 'pending' && !knownIds.contains(order.id)) {
            _notifyNewOrder(order);
          }
        }
      }
      setState(() {
        _orders = data.orders;
        _loading = false;
        _error = null;
        _offline = false;
      });
      widget.onNewOrders?.call(_inStage(0).length);
      OrderSound.instance.ring(_inStage(0).isNotEmpty);

      // El id del restaurante viene en la misma respuesta, asi que recien
      // ahora se puede escuchar el canal de la cocina.
      _restaurantId = data.restaurantId;
      unawaited(_startRealtime());
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      // Sin conexión no se puede aceptar ni saber si ya venció: se calla.
      OrderSound.instance.ring(false);
      // La sesión venció con el local abierto: que alguien vuelva a entrar.
      if (error.statusCode == 401 && widget.restaurant?.isOpen != false) {
        OrderSound.instance.ringUntilTouch();
      }

      // Si la que fallo fue una recarga silenciosa, se deja lo que ya estaba.
      if (silent) {
        setState(() => _offline = error.isTemporary);
        return;
      }

      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  /// Prende el tiempo real de la cocina.
  ///
  Future<void> _startRealtime() async {
    final int? restaurantId = _restaurantId;

    // Ya hay una escucha abierta, o todavia no sabemos cual es el restaurante.
    if (_startingRealtime ||
        _watch != null ||
        restaurantId == null ||
        restaurantId <= 0) {
      return;
    }
    _startingRealtime = true;

    // El canal de notificaciones y el permiso de Android 13+.
    //
    // Va ACA y no en main() porque las notificaciones hoy son del RESTAURANTE
    // (el cliente no las necesita), y esto hace que el cartel de "Permitir
    // notificaciones" salga la primera vez que el restaurante abre sus pedidos.
    unawaited(Notifications.instance.ensureReady());

    _connectedSub ??= Realtime.instance.connected.listen((bool connected) {
      if (mounted && connected) unawaited(_load(silent: true));
    });

    final RealtimeWatch watch;
    try {
      watch = await Realtime.instance.watchRestaurant(restaurantId);
    } catch (error) {
      // El tiempo real es OPCIONAL: si no se pudo abrir el canal, la lista
      // sigue andando como antes. Se deja en la consola para poder
      // diagnosticarlo.
      debugPrint('Tiempo real: no se pudo escuchar el restaurante ($error)');

      return;
    } finally {
      _startingRealtime = false;
    }

    if (!mounted) {
      await watch.close();

      return;
    }

    _watch = watch;
    _liveSub = watch.messages.listen((_) => unawaited(_load(silent: true)));
  }

  // Solo se notifica después de recuperar el pedido con los permisos actuales.
  void _notifyNewOrder(Order order) {
    final int units = order.items.fold<int>(
      0,
      (int sum, OrderItem item) => sum + item.quantity,
    );

    unawaited(
      Notifications.instance.newOrder(
        orderId: order.id,
        units: units,
        subtotal: order.subtotal,
      ),
    );
  }

  /// El boton que le toca a este pedido, o null si no le toca ninguno.
  ///
  /// Es solo para MOSTRAR: la guarda de verdad esta en el backend, en la
  /// maquina de estados del enum OrderStatus. Si esto se equivocara, el
  /// backend rechazaria el cambio igual.
  _Action? _actionFor(Order order) {
    if (order.canBeAccepted) {
      return const _Action(status: 'accepted', label: 'Aceptar');
    }

    if (order.canBePreparing) {
      return const _Action(status: 'preparing', label: 'Empezar a preparar');
    }

    if (order.canBeReady) {
      return const _Action(status: 'ready', label: 'Listo para recoger');
    }

    return null;
  }

  /// Mueve un pedido y recarga la lista.
  Future<void> _move(Order order, String status) async {
    if (_saving.containsKey(order.id)) {
      return;
    }
    setState(() => _saving[order.id] = status);

    try {
      final ApiClient api = await _session.client();
      await RestaurantOrderRepository(api).setStatus(order.id, status);

      if (!mounted) {
        return;
      }

      // Se recarga en vez de parchear la fila: la lista esta filtrada por
      // "en curso", asi que un pedido entregado tiene que DESAPARECER de aca.
      await _load(silent: true);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
      // La acción pudo guardarse aunque se perdiera su respuesta.
      await _load(silent: true);
    } finally {
      if (mounted) {
        setState(() => _saving.remove(order.id));
      }
    }
  }

  /// Rechazar es la unica accion que no se puede deshacer, asi que se pregunta.
  Future<void> _reject(Order order) async {
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            title: Text('¿Rechazar el pedido #${order.id}?'),
            content: const Text(
              'El cliente va a ver que no lo aceptaste, y no se puede '
              'deshacer. Si el problema es que no te da el tiempo, es mejor '
              'aceptarlo y marcarlo "muy ocupado".',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Volver'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Rechazar'),
              ),
            ],
          ),
        ) ??
        false;

    if (confirmed && mounted) {
      await _move(order, 'rejected');
    }
  }

  /// Los de una etapa. En «Nuevos» va primero el que vence antes: el servidor
  /// los manda del más nuevo al más viejo. En «Listos», los que ya se llevaron
  /// van al final.
  List<Order> _inStage(int stage) {
    final orders = _orders.where((order) => _stageOf(order) == stage).toList();
    if (stage == 0) return orders.reversed.toList();
    return [
      ...orders.where((order) => !order.isOnTheWay),
      ...orders.where((order) => order.isOnTheWay),
    ];
  }

  void _openHistory() => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const RestaurantHistoryScreen()),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: isWide(context) ? _wide() : _narrow(),
      ),
    ),
  );

  /// En computadora se ven las tres etapas a la vez, cada una con su scroll.
  Widget _wide() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LocalHeader(
        title: 'Pedidos',
        actions: [
          if (_offline) _offlineLine,
          LocalButton(
            icon: AppIcons.history,
            label: 'Historial',
            onPressed: _openHistory,
          ),
        ],
      ),
      _soundNotice(const EdgeInsets.fromLTRB(32, 0, 32, 16)),
      Expanded(
        child: _loading || _error != null
            ? ListView(primary: false, children: _list(_stage))
            : Padding(
                padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    for (var stage = 0; stage < 3; stage++)
                      Expanded(child: _column(stage)),
                  ],
                ),
              ),
      ),
    ],
  );

  Widget _column(int stage) => Container(
    key: ValueKey('orders-column-$stage'),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: const Color(0xFFF6F6F7),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 9,
            children: [
              Text(
                _stages[stage],
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (_inStage(stage).isNotEmpty)
                CountBadge(
                  _inStage(stage).length,
                  color: stage == 0 ? AppTheme.coralDeep : AppTheme.ink,
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            key: PageStorageKey('orders-column-$stage'),
            primary: false,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: _list(stage),
          ),
        ),
      ],
    ),
  );

  Widget _narrow() => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
    children: [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pedidos',
                  style: TextStyle(
                    fontSize: 28,
                    letterSpacing: -.7,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                _status(),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Historial de pedidos',
            icon: const Icon(AppIcons.history),
            style: IconButton.styleFrom(
              backgroundColor: AppTheme.fill,
              foregroundColor: AppTheme.ink,
              fixedSize: const Size.square(48),
            ),
            onPressed: _openHistory,
          ),
        ],
      ),
      const SizedBox(height: 12),
      _soundNotice(const EdgeInsets.only(bottom: 12)),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: 8,
          children: [
            for (var index = 0; index < 3; index++)
              FilterPill(
                key: ValueKey('restaurant-stage-$index'),
                label: _stages[index],
                count: _inStage(index).length,
                urgent: index == 0 && _inStage(0).isNotEmpty,
                selected: _stage == index,
                onTap: () => setState(() => _stage = index),
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      ..._list(_stage),
    ],
  );

  /// Al recargar la página, el navegador la deja muda hasta el primer toque.
  Widget _soundNotice(EdgeInsets padding) => ValueListenableBuilder<bool>(
    valueListenable: OrderSound.instance.blocked,
    builder: (context, blocked, _) => blocked
        ? Padding(
            padding: padding,
            child: const StatusLine(
              color: AppTheme.coralDeep,
              text: 'Sin sonido: tocá la pantalla para que suenen los pedidos',
            ),
          )
        : const SizedBox.shrink(),
  );

  static const _offlineLine = StatusLine(
    color: AppTheme.coralDeep,
    text: 'Sin conexión: pueden faltar pedidos',
  );

  Widget _status() {
    final restaurant = widget.restaurant;
    if (_offline) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: _offlineLine,
      );
    }
    if (restaurant == null) return const SizedBox.shrink();
    return InkWell(
      key: const ValueKey('orders-local-status'),
      onTap: widget.onStatus,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: LocalStatus(restaurant)),
            const Icon(
              AppIcons.chevronRight,
              size: 20,
              color: AppTheme.inkMuted,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _list(int stage) {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_error != null) {
      return [
        EmptyNotice(
          icon: AppIcons.cloudOff,
          title: 'No pudimos cargar los pedidos',
          message: _error!,
          action: FilledButton(
            onPressed: _load,
            child: const Text('Reintentar'),
          ),
        ),
      ];
    }
    final orders = _inStage(stage);
    if (orders.isEmpty) {
      return [
        EmptyNotice(
          icon: AppIcons.receipt,
          title: const [
            'No hay pedidos nuevos',
            'No hay nada en la cocina',
            'No hay pedidos listos',
          ][stage],
          message: stage == 0
              ? 'Cuando entre uno, te avisamos aquí.'
              : 'Los pedidos aparecen aquí cuando los vas avanzando.',
        ),
      ];
    }
    return [
      for (final order in orders)
        _OrderCard(
          key: ValueKey(order.id),
          order: order,
          action: _actionFor(order),
          savingStatus: _saving[order.id],
          onMove: (status) => _move(order, status),
          onReject: () => _reject(order),
        ),
    ];
  }
}

/// Una tarjeta de pedido, con lo que el restaurante necesita para trabajarlo.
class _OrderCard extends StatelessWidget {
  const _OrderCard({
    super.key,
    required this.order,
    required this.action,
    required this.savingStatus,
    required this.onMove,
    required this.onReject,
  });

  final Order order;
  final _Action? action;
  final String? savingStatus;
  final ValueChanged<String> onMove;
  final VoidCallback onReject;

  String get _savingLabel => switch (savingStatus) {
    'accepted' => 'Aceptando…',
    'preparing' => 'Guardando…',
    'ready' => 'Marcando listo…',
    _ => 'Rechazando…',
  };

  /// La hora en que entro el pedido (o en que se lo llevaron), en la hora del
  /// telefono.
  String get _time {
    final DateTime? created = order.pickedUpAt ?? order.createdAt;

    if (created == null) {
      return '';
    }

    final now = DateTime.now();
    final label = OrderPresentation.date(created);
    return DateUtils.isSameDay(created, now) ? label.split(' · ').last : label;
  }

  @override
  Widget build(BuildContext context) {
    final saving = savingStatus != null;
    final pin = order.status == 'ready' ? order.pickupPin : null;
    final caption = [
      switch (order.status) {
        'accepted' => 'Aceptado',
        'preparing' => 'Preparando',
        'picked_up' => 'El motorista ya lo recogió',
        _ => '',
      },
      _time,
    ].where((part) => part.isNotEmpty).join(' · ');
    final number = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '#${order.id}',
          semanticsLabel: 'Pedido ${order.id}',
          style: const TextStyle(
            fontSize: 22,
            letterSpacing: -.4,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(caption, style: _caption),
      ],
    );
    final reject = order.canBeRejected
        ? FilledButton(
            onPressed: saving ? null : onReject,
            style: _button.copyWith(
              backgroundColor: const WidgetStatePropertyAll(AppTheme.fill),
              foregroundColor: const WidgetStatePropertyAll(AppTheme.ink),
            ),
            child: const Text('Rechazar'),
          )
        : null;
    final main = FilledButton(
      onPressed: saving || action == null ? null : () => onMove(action!.status),
      style: action?.status == 'preparing'
          ? _button.copyWith(
              backgroundColor: const WidgetStatePropertyAll(AppTheme.ink),
            )
          : _button,
      // Con letra grande se achica en vez de partirse.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(saving ? _savingLabel : action?.label ?? ''),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE3E5E8), width: 1.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (order.canBeAccepted && order.acceptanceExpiresAt != null)
            _AcceptanceClock(order: order),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!order.isOnTheWay) ...[
                  // Si no cabe al lado, lo demás baja: el número no se parte.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      number,
                      if (order.status == 'ready')
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(AppIcons.motorcycle, size: 20),
                            SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Esperando motorista',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '\$${order.subtotal}',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Text('en platos', style: _caption),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
                if (pin != null) ...[
                  BrandPanel(
                    children: [
                      const Text('PIN de recogida', style: brandPanelCaption),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          pin.length == 6
                              ? '${pin.substring(0, 3)} ${pin.substring(3)}'
                              : pin,
                          style: const TextStyle(
                            fontSize: 44,
                            height: 1.2,
                            letterSpacing: 5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.brandYellow,
                          ),
                        ),
                      ),
                      const Text(
                        'Dáselo al motorista al entregarle la comida.',
                        style: TextStyle(fontSize: 15, height: 1.4),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
                if (!order.isOnTheWay) OrderItems(order: order),
                if (action != null || saving)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: LayoutBuilder(
                      builder: (context, box) =>
                          // Con letra muy grande, o en una columna angosta, no
                          // caben uno al lado del otro.
                          MediaQuery.textScalerOf(context).scale(10) > 15 ||
                              box.maxWidth < 240
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 10,
                              children: [main, ?reject],
                            )
                          : Row(
                              spacing: 10,
                              children: [
                                ?reject,
                                Expanded(child: main),
                              ],
                            ),
                    ),
                  ),
                OrderDetails(
                  order: order,
                  items: order.isOnTheWay,
                  pickedUp: order.isOnTheWay
                      ? caption.replaceFirst(' · ', '\n')
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _caption = TextStyle(fontSize: 14, height: 1.4, color: AppTheme.inkMuted);
final _button = FilledButton.styleFrom(
  minimumSize: const Size(0, 58),
  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
  textStyle: const TextStyle(
    fontFamily: AppTheme.font,
    fontSize: 17,
    fontWeight: FontWeight.w800,
  ),
);

/// El tiempo que queda para aceptar. En rojo cuando ya casi vence.
class _AcceptanceClock extends StatefulWidget {
  const _AcceptanceClock({required this.order});
  final Order order;
  @override
  State<_AcceptanceClock> createState() => _AcceptanceClockState();
}

class _AcceptanceClockState extends State<_AcceptanceClock> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deadline = widget.order.acceptanceExpiresAt!;
    final seconds = deadline
        .difference(DateTime.now())
        .inSeconds
        .clamp(0, 86400);
    final total = deadline
        .difference(widget.order.createdAt ?? DateTime.now())
        .inSeconds;
    final urgent = seconds < 90;
    final color = urgent ? const Color(0xFFA32A12) : const Color(0xFF5C4300);
    return ColoredBox(
      color: urgent ? const Color(0xFFFCE4DE) : const Color(0xFFFFF3C4),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(AppIcons.clock, size: 20, color: color),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    urgent ? 'Se vence pronto' : 'Tiempo para aceptar',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
                Text(
                  '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          LinearProgressIndicator(
            value: total <= 0 ? 0 : (seconds / total).clamp(0, 1),
            minHeight: 4,
            color: urgent ? AppTheme.coral : AppTheme.brandYellow,
            backgroundColor: Colors.transparent,
          ),
        ],
      ),
    );
  }
}
