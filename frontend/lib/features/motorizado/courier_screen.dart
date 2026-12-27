import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/auth_storage.dart';
import '../../core/location.dart';
import '../../core/notifications.dart';
import '../../core/push.dart';
import '../../core/realtime.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../shared/client_profile_widgets.dart';
import '../shared/brand_widgets.dart';
import '../shared/chat/order_chat_screen.dart';
import 'courier_presentation.dart';
import '../../models/order.dart';
import 'courier_profile.dart';
import 'pedidos/courier_order_repository.dart';
import 'pedidos/courier_gps_tracker.dart';
import 'pedidos/courier_history_screen.dart';

/// Destino del siguiente tramo de la entrega.
Uri courierDirectionsUri(Order order, {Place? origin}) {
  final bool delivering = order.status == 'picked_up';
  final double latitude = delivering
      ? order.delivery!.latitude
      : order.restaurant.latitude;
  final double longitude = delivering
      ? order.delivery!.longitude
      : order.restaurant.longitude;
  return Uri.https('www.google.com', '/maps/dir/', <String, String>{
    'api': '1',
    if (origin != null && origin.isReal && !origin.isApproximate)
      'origin': '${origin.latitude},${origin.longitude}',
    'destination': '$latitude,$longitude',
    'travelmode': 'driving',
  });
}

/// La app del motorizado.
///
/// Es el "Home / Disponibilidad" que pide la biblia, y es la ULTIMA pieza del
/// flujo: aca el pedido que el restaurante dejo listo por fin tiene quien lo
/// lleve.
class CourierScreen extends StatefulWidget {
  const CourierScreen({required this.onLogout, super.key});

  final VoidCallback? onLogout;

  @override
  State<CourierScreen> createState() => _CourierScreenState();
}

/// El paso que le toca al motorizado: a que estado va y como se llama el boton.
class _Step {
  const _Step({required this.status, required this.label});

  final String status;
  final String label;
}

class _CourierScreenState extends State<CourierScreen>
    with WidgetsBindingObserver {
  late final CourierGpsTracker _gps;

  /// Donde esta el motorizado.
  ///
  /// Arranca en la ubicacion de respaldo (Mall del Sol) y se reemplaza por la
  /// del telefono en cuanto llega. El backend la usa para el radio de 5 km.
  Place _place = LocationService.fallback;

  final Session _session = Session(AuthStorage());

  int _tab = 0;

  bool _available = false;
  List<Order> _nearby = <Order>[];
  List<Order> _mine = <Order>[];

  Map<String, dynamic>? _summary;
  String? _summaryError;

  bool _loading = true;
  bool _busy = false;
  bool _pinPromptOpen = false;
  String? _error;
  int _loadVersion = 0;

  /// La escucha del tiempo real de los pedidos disponibles. Null = no se pudo
  /// abrir.
  RealtimeWatch? _watch;

  int? _watchedOrder;
  bool _chatOpen = false;
  RealtimeWatch? _orderWatch;
  StreamSubscription<Map<String, dynamic>>? _orderSub;

  StreamSubscription<Map<String, dynamic>>? _liveSub;
  StreamSubscription<bool>? _connectedSub;

  /// La lista se está actualizando sola.
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _gps = CourierGpsTracker(
      repository: () async => CourierOrderRepository(await _session.client()),
      onAssignmentsChanged: () {
        if (mounted) unawaited(_load(silent: true));
      },
    )..addListener(_gpsChanged);
    Push.instance.showOrders.addListener(_showOrders);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Push.instance.showOrders.removeListener(_showOrders);
    _gps.removeListener(_gpsChanged);
    _gps.dispose();
    _liveSub?.cancel();
    _connectedSub?.cancel();

    // Cerrar la escucha NO es opcional: si no, este telefono quedaria suscrito
    // al canal de los disponibles y el backend seguiria mandando eventos a una
    // pantalla que ya nadie esta mirando.
    _watch?.close();
    _orderSub?.cancel();
    _orderWatch?.close();

    super.dispose();
  }

  void _gpsChanged() {
    if (!mounted) {
      return;
    }
    final position = _gps.latestPosition;
    setState(() {
      if (position != null &&
          DateTime.now().difference(position.timestamp) <=
              const Duration(seconds: 30)) {
        _place = Place(
          latitude: position.latitude,
          longitude: position.longitude,
          accuracyMeters: position.accuracy,
          isReal: true,
        );
      }
    });
  }

  void _syncGps() {
    _gps.setAvailable(_available);
    _gps.setOrders(
      _mine
          .where((o) => o.status == 'ready' || o.status == 'picked_up')
          .map((o) => o.id)
          .toSet(),
    );
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      unawaited(_gps.start());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_load(silent: true));
    }
  }

  /// Pide la ubicacion UNA vez y despues carga.
  ///
  /// A diferencia del Home del cliente, aca NO se vuelve a preguntar en cada
  /// actualizacion: el motorizado se mueve todo el dia, pero preguntarle al GPS
  /// en cada refresco lo haria lento sin ganar nada.
  Future<void> _start() async {
    final Place place = await LocationService().current();

    if (mounted) {
      setState(() => _place = place);
    }

    if (!mounted) {
      return;
    }
    await _load();

    if (mounted) _startRealtime();
  }

  /// Carga todo: disponibilidad, cercanos y los mios.
  ///
  /// [silent] es para cuando la recarga la PIDIO el tiempo real: ahi no se
  /// muestra el circulito ni se borra lo que ya estaba en pantalla. Si el aviso
  /// llega y el telefono justo se quedo sin datos, el motorizado se queda con
  /// lo que ya tenia: algo viejo a la vista es mejor que una pantalla vacia
  /// cuando esta arriba de la moto.
  Future<void> _load({bool silent = false}) async {
    final int version = ++_loadVersion;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final ApiClient api = await _session.client();
      final CourierOrderRepository repository = CourierOrderRepository(api);

      final bool available = await repository.loadAvailability();

      // Los cercanos solo se piden si esta disponible. Si no lo esta, no hay
      // nada que mostrar y seria una peticion de mas.
      final List<Order> nearby = available
          ? await repository.loadAvailable(
              latitude: _place.latitude,
              longitude: _place.longitude,
            )
          : <Order>[];

      final List<Order> mine = await repository.loadMine();
      Map<String, dynamic>? summary;
      String? summaryError;
      try {
        summary = await repository.loadSummary();
      } on ApiException {
        summaryError =
            'No pudimos actualizar el resumen. Tocá Actualizar para reintentar.';
      }

      if (!mounted || version != _loadVersion) {
        return;
      }

      setState(() {
        _available = available;
        _nearby = nearby;
        _mine = mine;
        _summary = summary;
        _summaryError = summaryError;
        _loading = false;
        _error = null;
      });
      _syncGps();
      unawaited(_watchCurrentOrder());
    } on ApiException catch (error) {
      if (!mounted || version != _loadVersion) {
        return;
      }

      // Si la que fallo fue una recarga silenciosa, se deja lo que ya estaba.
      if (silent) {
        return;
      }

      // A mitad de una entrega no se le quita la dirección por falta de señal.
      final keep = _mine.isNotEmpty && error.isTemporary;
      setState(() {
        _error = keep ? null : error.message;
        _loading = false;
      });
      if (keep) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  /// Prende el tiempo real de los pedidos disponibles.
  ///
  /// Todo esto es 'si se puede': si Reverb no esta disponible, la pantalla
  /// sigue andando con el boton de arriba o deslizando hacia abajo.
  Future<void> _startRealtime() async {
    // Ya hay una escucha abierta.
    if (_watch != null) {
      return;
    }

    // El canal de notificaciones y el permiso de Android 13+. Este telefono es
    // el del MOTORIZADO, asi que aca se usa su canal (ver notifications.dart).
    unawaited(Notifications.instance.ensureReady());

    _connectedSub ??= Realtime.instance.connected.listen((bool connected) {
      if (mounted) {
        setState(() => _connected = connected);
      }
    });

    // El valor de AHORA ademas del stream: un stream de broadcast no repite el
    // ultimo valor, y esta pantalla puede abrirse con la conexion ya hecha.
    if (mounted) {
      setState(() => _connected = Realtime.instance.isConnected);
    }

    final RealtimeWatch watch;
    try {
      watch = await Realtime.instance.watchCouriers();
    } catch (error) {
      // El tiempo real es OPCIONAL: si no se pudo abrir el canal, la lista
      // sigue andando como antes. Se deja en la consola para poder
      // diagnosticarlo.
      debugPrint('Tiempo real: no se pudo escuchar los disponibles ($error)');

      return;
    }

    if (!mounted) {
      await watch.close();

      return;
    }

    _watch = watch;
    _liveSub = watch.messages.listen(_onLiveMessage);
  }

  /// Los mensajes del cliente solo llegan por el canal de su pedido.
  Future<void> _watchCurrentOrder() async {
    final int? id = _mine.isEmpty ? null : _mine.first.id;
    if (id == _watchedOrder) return;
    _watchedOrder = id;
    unawaited(_orderSub?.cancel());
    unawaited(_orderWatch?.close());
    _orderSub = null;
    _orderWatch = null;
    if (id == null) return;
    try {
      final RealtimeWatch watch = await Realtime.instance.watchOrder(id);
      if (!mounted || _watchedOrder != id) return await watch.close();
      _orderWatch = watch;
      // Con el chat encima no se recarga por cada mensaje: se hace al volver.
      _orderSub = watch.messages.listen((_) {
        if (!_chatOpen) _load(silent: true);
      });
    } catch (error) {
      debugPrint('Tiempo real: no se pudo escuchar el pedido ($error)');
    }
  }

  Future<void> _openChat(Order order) async {
    _chatOpen = true;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => OrderChatScreen(orderId: order.id, isCourier: true),
      ),
    );
    _chatOpen = false;
    if (mounted) await _load(silent: true);
  }

  /// Llego un aviso sobre los pedidos disponibles.
  ///
  /// Dos cosas, en este orden: primero se fija si hay que SONAR, y despues
  /// recarga. El orden importa: para saber si el pedido le sirve a este
  /// motorizado hay que preguntarle a la API, que filtra por el radio.
  void _onLiveMessage(Map<String, dynamic> payload) {
    _ringIfNewAvailable(payload);

    _load(silent: true);
  }

  /// Suena SOLO cuando un pedido ENTRA a la lista de disponibles.
  ///
  /// El aviso solo trae el id. La API confirma si sigue libre y esta cerca.
  void _ringIfNewAvailable(Map<String, dynamic> payload) {
    final dynamic orderId = payload['order_id'];

    // Durante una entrega no suena: esos pedidos ni se muestran.
    if (!_available || _mine.isNotEmpty || orderId is! int) {
      return;
    }

    // Ya estaba en la lista: no suena dos veces por el mismo pedido.
    if (_nearby.any((Order other) => other.id == orderId)) {
      return;
    }

    unawaited(_ringWhenConfirmed(orderId));
  }

  /// Pregunta si el pedido esta entre los disponibles DE ESTE motorizado.
  ///
  /// Es el mismo filtro que usa la pantalla para pintar la lista (el radio de
  /// 5 km lo aplica el backend), asi que no puede pasar que suene un pedido que
  /// despues no aparece en ningun lado.
  Future<void> _ringWhenConfirmed(int orderId) async {
    try {
      final ApiClient api = await _session.client();
      final CourierOrderRepository repository = CourierOrderRepository(api);
      final List<Order> nearby = await repository.loadAvailable(
        latitude: _place.latitude,
        longitude: _place.longitude,
      );

      final int index = nearby.indexWhere((Order order) => order.id == orderId);

      if (index < 0) {
        return;
      }

      final Order order = nearby[index];
      final String distance = order.distanceKm == null
          ? 'Sin distancia'
          : 'a ${order.distanceKm!.toStringAsFixed(1)} km';

      await Notifications.instance.availableOrder(
        orderId: orderId,
        detail: '$distance · ${order.restaurant.name} · \$${order.total}',
      );
    } on ApiException catch (error) {
      // No suena si no se pudo confirmar. Es a proposito: un aviso por un
      // pedido que no se puede tomar es peor que no avisar.
      debugPrint('Notificaciones: no se pudo confirmar el pedido ($error)');
    }
  }

  /// Envuelve una accion: bloquea, avisa si falla, y recarga.
  ///
  /// Las tres acciones (disponibilidad, tomar, avanzar) comparten esto para no
  /// repetir el mismo try/catch tres veces.
  Future<void> _run(Future<void> Function() action, {String? okMessage}) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);

    try {
      await action();

      if (!mounted) {
        return;
      }

      if (okMessage != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(okMessage)));
      }

      await _load();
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
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _setAvailability(bool value) {
    return _run(
      () async {
        final ApiClient api = await _session.client();
        await CourierOrderRepository(api).setAvailability(isAvailable: value);
      },
      okMessage: value
          ? 'Estás disponible. Te van a aparecer pedidos cerca.'
          : 'Quedaste como no disponible.',
    );
  }

  /// Toma un pedido.
  ///
  /// Se pregunta antes porque tomar un pedido es un COMPROMISO: el restaurante
  /// lo ve asignado y el cliente espera. Un toque sin querer no se deshace.
  ///
  /// (La biblia habla de 30 segundos para aceptar, que tiene sentido cuando
  /// hay notificaciones en tiempo real. Eso llega con Reverb, en el paso 6.)
  Future<void> _take(Order order) async {
    final bool confirmed = await _confirm(
      title: '¿Tomar el pedido #${order.id}?',
      message:
          'Te comprometés a recogerlo en ${order.restaurant.name}. '
          'La dirección de entrega aparece después de tomar el pedido. '
          'Durante tus entregas se comparte tu GPS con el cliente.',
      actionLabel: 'Tomar',
    );

    if (!confirmed || !mounted) {
      return;
    }

    await _run(() async {
      final ApiClient api = await _session.client();
      await CourierOrderRepository(api).take(order.id);
    }, okMessage: 'Pedido #${order.id} tomado.');
  }

  /// El boton que le toca a este pedido, o null si no le toca ninguno.
  ///
  /// Es solo para MOSTRAR: la guarda de verdad esta en el backend, en la
  /// maquina de estados del enum OrderStatus.
  _Step? _stepFor(Order order) {
    if (order.status == 'ready') {
      return const _Step(status: 'picked_up', label: 'Recogí el pedido');
    }

    if (order.status == 'picked_up') {
      return const _Step(status: 'delivered', label: 'Confirmar entrega');
    }

    return null;
  }

  Future<void> _advance(Order order, _Step step) async {
    if (_busy || _pinPromptOpen) return;
    final pickingUp = step.status == 'picked_up';
    final pinRequired = pickingUp
        ? order.pickupPinRequired
        : order.deliveryPinRequired;
    String? pin;
    if (pinRequired) {
      _pinPromptOpen = true;
      try {
        pin = await _sheet<String>(
          CourierPinSheet(order: order, pickingUp: pickingUp),
        );
      } finally {
        _pinPromptOpen = false;
      }
      if (pin == null || !mounted) return;
    } else if (!pickingUp) {
      final bool confirmed = await _confirm(
        title: '¿Marcar el pedido #${order.id} como entregado?',
        message:
            'Se cobra \$${order.total} en efectivo al cliente. '
            '${order.change == null ? '' : 'Si paga con \$${order.cashWith}, dale \$${order.change} de vuelto. '}'
            'Después no se puede deshacer.',
        actionLabel: 'Entregado',
      );

      if (!confirmed || !mounted) {
        return;
      }
    }

    await _run(
      () async {
        final ApiClient api = await _session.client();
        await CourierOrderRepository(api).setStatus(
          order.id,
          step.status,
          pickupPin: pickingUp ? pin : null,
          deliveryPin: pickingUp ? null : pin,
        );
      },
      okMessage: step.status == 'delivered'
          ? 'Pedido #${order.id} entregado. ¡Buen trabajo!'
          : 'Pedido #${order.id} recogido.',
    );
  }

  /// Hoja blanca desde abajo. El tema se pone acá porque esta pantalla lo
  /// aplica por debajo de su propio contexto.
  Future<T?> _sheet<T>(Widget child) => showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => child,
  );

  Future<bool> _confirm({
    required String title,
    required String message,
    required String actionLabel,
  }) async {
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(actionLabel),
              ),
            ],
          ),
        ) ??
        false;

    return confirmed;
  }

  Future<void> _navigate(Order order) async {
    try {
      final position = _gps.latestPosition;
      final origin =
          position != null &&
              DateTime.now().difference(position.timestamp) <=
                  const Duration(seconds: 30)
          ? Place(
              latitude: position.latitude,
              longitude: position.longitude,
              accuracyMeters: position.accuracy,
              isReal: true,
            )
          : null;
      if (await launchUrl(
        courierDirectionsUri(order, origin: origin),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (error) {
      debugPrint('No se pudo abrir la navegación: $error');
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No pudimos abrir Google Maps. Intentá de nuevo.'),
      ),
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await _sheet<bool>(const ClientLogoutSheet());
    if (confirmed == true && mounted) {
      _gps.setAvailable(false);
      _gps.setOrders({});
      widget.onLogout?.call();
    }
  }

  void _showOrders() => _selectTab(0);

  void _selectTab(int index) {
    setState(() {
      _tab = index;
    });
    if (index == 0) {
      _load(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _selectTab(0);
        }
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: IndexedStack(
                  index: _tab,
                  children: [
                    _body(),
                    _tab == 1
                        ? const CourierHistoryScreen(embedded: true)
                        : const SizedBox.shrink(),
                    _tab == 2
                        ? CourierProfile(
                            onLogout: widget.onLogout != null && !_busy
                                ? _confirmLogout
                                : null,
                          )
                        : const SizedBox.shrink(),
                  ],
                ),
              ),
              if (_tab == 0 && !_loading && _error == null) _orderActions(),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBarTheme(
          data: NavigationBarThemeData(
            iconTheme: WidgetStateProperty.resolveWith(
              (states) => IconThemeData(
                color: states.contains(WidgetState.selected)
                    ? AppTheme.ink
                    : AppTheme.inkMuted,
              ),
            ),
            labelTextStyle: const WidgetStatePropertyAll(
              TextStyle(color: AppTheme.ink, fontSize: 12),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _selectTab,
            backgroundColor: Colors.white,
            indicatorColor: AppTheme.fill,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.two_wheeler_rounded),
                label: 'Inicio',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_rounded),
                label: 'Historial',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Perfil',
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _refreshButton() => IconButton(
    onPressed: _busy ? null : _load,
    tooltip: 'Actualizar',
    icon: const Icon(Icons.refresh_rounded),
    style: IconButton.styleFrom(
      backgroundColor: AppTheme.fill,
      foregroundColor: AppTheme.ink,
      fixedSize: const Size.square(48),
    ),
  );

  Widget _nearbyHeading() {
    final count = _nearby.length;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _loading
                    ? 'Buscando pedidos…'
                    : count == 0
                    ? 'Pedidos cerca'
                    : count == 1
                    ? '1 pedido cerca'
                    : '$count pedidos cerca',
                style: const TextStyle(
                  fontSize: 21,
                  letterSpacing: -.4,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (_connected && _available && !_loading)
                const Text(
                  'Se actualiza solo',
                  style: TextStyle(fontSize: 14, color: AppTheme.inkMuted),
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _refreshButton(),
      ],
    );
  }

  Widget _gpsLabel({required bool onMap}) => CourierGpsLabel(
    message: _gps.message,
    onStart: _gps.running ? null : () => _gps.start(ask: true),
    style: onMap
        ? const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppTheme.ink,
          )
        : brandPanelCaption,
  );

  Widget _body() {
    if (_loading) {
      return Column(
        children: [
          Padding(padding: const EdgeInsets.all(16), child: _nearbyHeading()),
          const Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      );
    }

    if (_error != null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyNotice(
            icon: Icons.cloud_off_rounded,
            title: 'No pudimos cargar tus pedidos',
            message: _error!,
            action: FilledButton(
              onPressed: _load,
              child: const Text('Reintentar'),
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        children: <Widget>[
          for (final Order order in _mine)
            CourierDelivery(
              order: order,
              onNavigate: _busy ? null : () => _navigate(order),
              onChat: () => _openChat(order),
              controls: order != _mine.first
                  ? null
                  : Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Material(
                              color: Colors.white,
                              elevation: 2,
                              borderRadius: BorderRadius.circular(20),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                child: _gpsLabel(onMap: true),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _refreshButton(),
                      ],
                    ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: CourierStatusCard(
              available: _available,
              onChanged: _busy ? null : _setAvailability,
              gps: _available && _mine.isEmpty ? _gpsLabel(onMap: false) : null,
              summary: _summary,
              error: _summaryError,
              onHistory: () => _selectTab(1),
            ),
          ),
          // Una entrega a la vez: los demás pedidos vuelven al terminar esta.
          if (_mine.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _nearbyHeading(),
                  const SizedBox(height: 14),
                  if (!_available)
                    const EmptyNotice(
                      icon: Icons.two_wheeler_rounded,
                      title: 'Estás fuera de ruta',
                      message: 'Ponete disponible para ver los pedidos cerca.',
                    )
                  else if (_nearby.isEmpty)
                    EmptyNotice(
                      icon: Icons.two_wheeler_rounded,
                      title: 'No hay pedidos por ahora',
                      message: _connected
                          ? 'Dejá la app abierta: te avisamos cuando salga uno.'
                          : 'Deslizá hacia abajo para actualizar.',
                    )
                  else
                    for (final Order order in _nearby)
                      CourierAvailableCard(
                        order: order,
                        onTake: _busy ? null : () => _take(order),
                      ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _orderActions() {
    final orders = _mine.where((order) => _stepFor(order) != null).toList();
    if (orders.isEmpty) {
      return const SizedBox.shrink();
    }
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppTheme.line)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.3,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final order in orders)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: order == orders.last ? 0 : AppSpacing.sm,
                  ),
                  child: FilledButton(
                    key: ValueKey('courier-action-${order.id}'),
                    onPressed: _busy
                        ? null
                        : () => _advance(order, _stepFor(order)!),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(58),
                      textStyle: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            orders.length == 1
                                ? _stepFor(order)!.label
                                : '${_stepFor(order)!.label} · #${order.id}',
                            textAlign: TextAlign.center,
                          ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
