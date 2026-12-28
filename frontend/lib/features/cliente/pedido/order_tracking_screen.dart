import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/api_client.dart';
import '../../../core/app_icons.dart';
import '../../../core/auth_storage.dart';
import '../../../core/realtime.dart';
import '../../../core/session.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/torogo_map.dart';
import '../../../models/order.dart';
import '../../../models/courier_location.dart';
import '../../shared/chat/order_chat_screen.dart';
import 'order_repository.dart';
import 'order_tracking_content.dart';

/// El seguimiento de UN pedido.
///
/// Muestra el recorrido con la hora de cada paso. Esas horas las pone el
/// BACKEND cuando el pedido cambia de estado (ver OrderStatus::timestampColumn
/// en el backend), asi que esto es el historial de lo que paso de verdad, no
/// una estimacion.
class OrderTrackingScreen extends StatefulWidget {
  const OrderTrackingScreen({required this.orderId, super.key});

  final int orderId;

  /// Lleva nombre para no abrir dos veces el mismo pedido al tocar un aviso.
  static Route<void> route(int orderId) => MaterialPageRoute<void>(
    settings: RouteSettings(name: 'pedido-$orderId'),
    builder: (_) => OrderTrackingScreen(orderId: orderId),
  );

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen>
    with WidgetsBindingObserver {
  Order? _gpsOrder;
  CourierLocation? _location;
  OrderArrival? _arrival;
  Timer? _gpsTimer;
  bool _locating = false;
  bool _gpsError = false;
  bool _cancelling = false;
  bool _chatOpen = false;
  int _orderVersion = 0;
  late Future<Order> _future;

  /// El pedido tal como lo conto el tiempo real (WebSocket).
  ///
  /// Manda sobre lo que trajo el HTTP: si ya nos avisaron que el restaurante lo
  /// acepto, mostrar la version vieja mientras la peticion viaja seria mostrar
  /// algo que ya sabemos que es falso.
  Order? _liveOrder;

  /// La escucha del WebSocket de este pedido. Null = no se pudo abrir.
  RealtimeWatch? _watch;

  StreamSubscription<Map<String, dynamic>>? _liveSub;
  StreamSubscription<bool>? _connectedSub;

  /// ¿El WebSocket esta conectado AHORA?
  ///
  /// Se muestra sobre el mapa. Importa porque, cuando el tiempo real no
  /// anda, no hay ningun sintoma: la pantalla simplemente no se actualiza sola.
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = _load();
    _startRealtime();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _gpsTimer?.cancel();
    _liveSub?.cancel();
    _connectedSub?.cancel();

    // Cerrar la escucha NO es opcional: si no, este telefono quedaria suscrito
    // al canal del pedido y el backend seguiria mandando eventos a una pantalla
    // que ya nadie esta mirando.
    _watch?.close();

    super.dispose();
  }

  /// Prende el tiempo real para este pedido.
  ///
  /// Todo esto es "si se puede": si Reverb no esta disponible, no se rompe
  /// nada y la pantalla queda como estaba, con el boton de actualizar y el
  /// deslizar para refrescar.
  Future<void> _startRealtime() async {
    _connectedSub = Realtime.instance.connected.listen((bool connected) {
      if (mounted) {
        setState(() => _connected = connected);
      }
    });

    // El valor de AHORA, ademas del stream: un stream de broadcast no repite el
    // ultimo valor, y si la conexion ya estaba establecida antes de abrir esta
    // pantalla, el listener de arriba no recibiria nada.
    if (mounted) {
      setState(() => _connected = Realtime.instance.isConnected);
    }

    final RealtimeWatch watch;
    try {
      watch = await Realtime.instance.watchOrder(widget.orderId);
    } catch (error) {
      // El tiempo real es OPCIONAL: si no se pudo ni abrir el canal, la
      // pantalla sigue como estaba, con el boton de actualizar.
      //
      // Se deja escrito en la consola para poder diagnosticarlo, y NO se le
      // muestra nada al cliente: un pedido que se puede actualizar a mano no es
      // un problema que el tenga que resolver.
      //
      // OJO al diagnosticar: si el token venciera, el error va a aparecer como
      // "Unhandled Exception ... Failed to get authorization data", porque el
      // paquete hace la autorizacion por dentro y no la devuelve. Ese mensaje
      // significa que /api/broadcasting/auth rechazo el token.
      debugPrint('Tiempo real: no se pudo escuchar el pedido ($error)');

      return;
    }

    if (!mounted) {
      // La pantalla se cerro mientras se conectaba. Se suelta el canal para no
      // dejarlo abierto.
      await watch.close();

      return;
    }

    _watch = watch;
    _liveSub = watch.messages.listen(_onLiveUpdate);
  }

  // Consultar por HTTP aplica los permisos actuales, aunque el canal siga abierto.
  void _onLiveUpdate(Map<String, dynamic> payload) {
    // Con el chat encima no se recarga por cada mensaje: se hace al volver.
    if (!_chatOpen && payload['order_id'] == widget.orderId) {
      _reload();
    }
  }

  Future<Order> _load() async {
    final version = ++_orderVersion;
    final ApiClient api = await Session(AuthStorage()).client();

    // Se pide de nuevo en vez de recibirlo de la pantalla anterior: mientras el
    // cliente venia caminando hasta aca, el restaurante pudo haberlo aceptado.
    final Order order;
    try {
      order = await OrderRepository(api).show(widget.orderId);
    } on ApiException catch (error) {
      // Sin señal en la puerta, el cliente igual necesita su PIN.
      final known = _gpsOrder;
      if (known == null || !error.isTemporary) rethrow;
      if (version == _orderVersion) _gpsError = true;
      return known;
    }
    if (mounted && version == _orderVersion) {
      _gpsError = false;
      _syncLocation(order);
    }
    return order;
  }

  void _syncLocation(Order order) {
    if (_gpsOrder?.courier?.id != order.courier?.id || !order.isActive) {
      _location = null;
    }
    _gpsOrder = order;
    _arrival = order.arrival;
    if (!order.isActive || (order.courier == null && order.arrival == null)) {
      _gpsTimer?.cancel();
      _gpsTimer = null;
      return;
    }
    _gpsTimer ??= Timer.periodic(const Duration(seconds: 10), (timer) {
      if (mounted &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.of(context)?.isCurrent == true) {
        // Cocinando, la hora se corre si se atrasan: se pide cada minuto.
        if (_gpsOrder?.courier != null) {
          unawaited(_loadLocation());
        } else if (timer.tick % 6 == 0) {
          _reload();
        }
      }
    });
    unawaited(_loadLocation());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _gpsOrder?.isActive == true) {
      _reload();
    }
  }

  Future<void> _loadLocation() async {
    final order = _gpsOrder;
    if (_locating ||
        order == null ||
        !order.isActive ||
        order.courier == null) {
      return;
    }
    _locating = true;
    final version = _orderVersion;
    try {
      final api = await Session(AuthStorage()).client();
      final data = await OrderRepository(api).courierLocation(order.id);
      if (!mounted || version != _orderVersion) {
        return;
      }
      if (data['courier_id'] != order.courier!.id ||
          data['status'] != order.status) {
        setState(() => _location = null);
        _reload();
        return;
      }
      final raw = data['location'];
      setState(() {
        _location = raw is Map<String, dynamic>
            ? CourierLocation.fromJson(raw)
            : null;
        _arrival = Order.arrivalFrom(data['arrival']);
        _gpsError = false;
      });
    } on ApiException {
      if (mounted && version == _orderVersion) {
        setState(() => _gpsError = true);
      }
    } finally {
      _locating = false;
    }
  }

  void _reload() {
    // La pantalla pudo haberse cerrado mientras el aviso venia en camino:
    // setState sobre una pantalla que ya no existe es un error de verdad, no un
    // aviso.
    if (!mounted) {
      return;
    }

    setState(() {
      // Lo que llega por HTTP manda: se tira lo que habia pintado el tiempo
      // real, para no mezclar dos versiones del mismo pedido.
      _liveOrder = null;
      _future = _load();
    });
  }

  Future<void> _openChat() async {
    _chatOpen = true;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            OrderChatScreen(orderId: widget.orderId, isCourier: false),
      ),
    );
    _chatOpen = false;
    // Lo que se leyó en el chat ya no cuenta como nuevo.
    _reload();
  }

  Future<void> _cancel() async {
    if (_cancelling) {
      return;
    }
    setState(() => _cancelling = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('¿Cancelar el pedido #${widget.orderId}?'),
          content: const Text('Si lo cancelás, no tenés que pagar.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Seguir esperando'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Sí, cancelar'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) {
        return;
      }
      final api = await Session(AuthStorage()).client();
      final order = await OrderRepository(api).cancel(widget.orderId);
      if (!mounted) {
        return;
      }
      _orderVersion++;
      _syncLocation(order);
      setState(() => _liveOrder = order);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      // Ante un fallo de red, consultar el estado antes de dar por fallida la cancelación.
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.statusCode == null
                ? 'No pudimos confirmar la cancelación. Revisá el estado del pedido antes de reintentar.'
                : error.message,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _cancelling = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: FutureBuilder<Order>(
      future: _future,
      builder: (context, snapshot) {
        final order = _liveOrder ?? snapshot.data;
        if (order != null && order.isActive) {
          return isWide(context)
              ? Scaffold(appBar: const WebBar(), body: _wide(order))
              : Scaffold(body: _active(order));
        }
        return Scaffold(
          appBar: AppBar(
            actions: [
              if (order != null)
                IconButton(
                  onPressed: _reload,
                  tooltip: 'Actualizar',
                  icon: const Icon(AppIcons.refresh),
                ),
            ],
          ),
          body: order != null
              ? _closed(order)
              : snapshot.connectionState == ConnectionState.waiting
              ? const Center(child: CircularProgressIndicator())
              : _failure(snapshot.error),
        );
      },
    ),
  );

  Widget _content(Order order) => OrderTrackingContent(
    order: order,
    arrival: _arrival,
    cancelling: _cancelling,
    onCancel: _cancel,
    onChat: _openChat,
    closedMap: TorogoMap(points: _points(order), fitPoints: true),
  );

  Widget _closed(Order order) => RefreshIndicator(
    onRefresh: () async => _reload(),
    child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: _content(order),
        ),
      ),
    ),
  );

  /// Computadora: los datos a la izquierda y el mapa ocupa el resto.
  Widget _wide(Order order) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 420,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: _content(order),
        ),
      ),
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) => _OrderMap(
            points: _points(order),
            lines: _lines(order),
            courier: _freshLocation,
            status: _locationStatus(order),
            height: box.maxHeight,
            inset: const EdgeInsets.all(36),
            onRefresh: _reload,
            showBack: false,
          ),
        ),
      ),
    ],
  );

  Widget _active(Order order) => LayoutBuilder(
    builder: (context, constraints) {
      // La hoja nunca baja de aquí: así el crédito de OpenStreetMap y los
      // controles del mapa quedan siempre a la vista en la posición normal.
      const sheet = .58;
      const corner = 28.0;
      return Stack(
        children: [
          _OrderMap(
            points: _points(order),
            lines: _lines(order),
            courier: _freshLocation,
            status: _locationStatus(order),
            height: constraints.maxHeight * (1 - sheet) + corner,
            // Arriba y a los lados van los botones del mapa.
            inset: EdgeInsets.fromLTRB(
              36,
              MediaQuery.paddingOf(context).top + 36,
              36,
              corner,
            ),
            onRefresh: _reload,
          ),
          DraggableScrollableSheet(
            initialChildSize: sheet,
            minChildSize: sheet,
            maxChildSize: .92,
            builder: (context, controller) => Material(
              color: Colors.white,
              elevation: 8,
              clipBehavior: Clip.antiAlias,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(corner),
              ),
              child: SingleChildScrollView(
                controller: controller,
                padding: EdgeInsets.fromLTRB(
                  20,
                  10,
                  20,
                  24 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFC9CDD2),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _content(order),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _failure(Object? error) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(AppIcons.cloudOff, size: 40, color: AppTheme.inkMuted),
          const SizedBox(height: 16),
          Text(
            error is ApiException
                ? error.message
                : 'No pudimos cargar el pedido.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _reload, child: const Text('Reintentar')),
        ],
      ),
    ),
  );

  CourierLocation? get _freshLocation =>
      _location?.isFresh == true ? _location : null;

  /// Lo que dice la pastilla sobre el mapa. Null = no hay nada que avisar.
  ({String label, bool live})? _locationStatus(Order order) {
    final location = _freshLocation;
    if (_gpsError) {
      return (
        label: location == null ? 'Sin conexión' : 'Última ubicación',
        live: false,
      );
    }
    if (order.courier == null) {
      return _connected ? (label: 'En vivo', live: true) : null;
    }
    if (location == null) {
      return (label: 'Esperando ubicación', live: false);
    }
    final minutes = DateTime.now().difference(location.capturedAt).inMinutes;
    return minutes < 1
        ? (label: 'Ubicación en vivo', live: true)
        : (label: 'Ubicación hace $minutes min', live: false);
  }

  /// De dónde viene (gris) y lo que le falta (negro). Son rectas punteadas
  /// porque no sabemos por qué calle va: una línea seguida diría que sí.
  List<Polyline> _lines(Order order) {
    final location = _freshLocation;
    final delivery = order.delivery;
    if (order.status != 'picked_up' || location == null || delivery == null) {
      return const [];
    }
    final here = LatLng(location.latitude, location.longitude);
    Polyline line(double latitude, double longitude, Color color) => Polyline(
      points: [here, LatLng(latitude, longitude)],
      color: color,
      strokeWidth: 4,
      pattern: StrokePattern.dashed(segments: const [10, 8]),
    );
    return [
      line(
        order.restaurant.latitude,
        order.restaurant.longitude,
        const Color(0xFF9AA0A8),
      ),
      line(delivery.latitude, delivery.longitude, AppTheme.ink),
    ];
  }

  List<MapPoint> _points(Order order) {
    final location = _freshLocation;
    final delivery = order.delivery;
    return [
      MapPoint(
        latitude: order.restaurant.latitude,
        longitude: order.restaurant.longitude,
        icon: AppIcons.store,
        color: AppTheme.inkMuted,
      ),
      if (delivery != null)
        MapPoint(
          latitude: delivery.latitude,
          longitude: delivery.longitude,
          icon: AppIcons.home,
          color: AppTheme.ink,
        ),
      // El motorista va de último para que quede encima de los otros dos.
      if (location != null)
        MapPoint(
          latitude: location.latitude,
          longitude: location.longitude,
          icon: AppIcons.motorcycle,
          color: AppTheme.coral,
        ),
    ];
  }
}

class _OrderMap extends StatefulWidget {
  const _OrderMap({
    required this.points,
    required this.lines,
    required this.courier,
    required this.status,
    required this.height,
    required this.inset,
    required this.onRefresh,
    this.showBack = true,
  });

  final bool showBack;

  final List<MapPoint> points;
  final List<Polyline> lines;
  final CourierLocation? courier;
  final ({String label, bool live})? status;
  final double height;
  final EdgeInsets inset;
  final VoidCallback onRefresh;

  @override
  State<_OrderMap> createState() => _OrderMapState();
}

class _OrderMapState extends State<_OrderMap> {
  final _controller = MapController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          TorogoMap(
            controller: _controller,
            points: widget.points,
            lines: widget.lines,
            fitPoints: true,
            height: widget.height,
            radius: 0,
            inset: widget.inset,
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.showBack)
                    _MapButton(
                      icon: AppIcons.back,
                      tooltip: 'Volver',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  Expanded(
                    child: status == null
                        ? const SizedBox.shrink()
                        : Center(
                            heightFactor: 1,
                            child: _StatusPill(status.label, live: status.live),
                          ),
                  ),
                  Column(
                    children: [
                      _MapButton(
                        icon: AppIcons.refresh,
                        tooltip: 'Actualizar',
                        onPressed: widget.onRefresh,
                      ),
                      const SizedBox(height: 8),
                      _MapButton(
                        icon: AppIcons.myLocation,
                        tooltip: widget.courier == null
                            ? 'Centrar mapa'
                            : 'Ver motorista en el mapa',
                        onPressed: _center,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _center() {
    if (widget.courier != null) {
      _controller.move(widget.points.last.latLng, 15);
    } else {
      _controller.fitCamera(TorogoMap.fit(widget.points, widget.inset));
    }
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    tooltip: tooltip,
    icon: Icon(icon, size: 22),
    style: IconButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: AppTheme.ink,
      fixedSize: const Size.square(44),
      elevation: 3,
      shadowColor: Colors.black38,
    ),
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.label, {required this.live});

  final String label;
  final bool live;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(8, 7, 8, 0),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 2)),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 4,
          backgroundColor: live ? AppTheme.success : AppTheme.inkMuted,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            key: const ValueKey('courier-gps-status'),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
        ),
      ],
    ),
  );
}
