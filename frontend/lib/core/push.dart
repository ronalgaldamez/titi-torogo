import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_storage.dart';
import 'notifications.dart';
import 'realtime.dart';
import 'session.dart';

/// Los avisos que llegan con la app cerrada (Firebase).
///
/// Android los muestra solo, con los canales de `notifications.dart`. Aca se
/// registra el telefono en la sesion y se atiende el toque.
///
/// Es opcional, como el tiempo real: sin `google-services.json` o sin Google
/// Play la app anda igual, pero avisa solo mientras esta abierta.
class Push {
  Push._();

  static final Push instance = Push._();

  /// El servidor sabe a que telefono avisarle en esta sesion.
  bool get active => _active;
  bool _active = false;

  /// Sube al cerrar sesion: un registro a medias no cuenta para la siguiente.
  int _session = 0;
  bool _listening = false;

  /// Altas y bajas van en fila: salir y entrar rapido no las cruza.
  Future<void> _queue = Future<void>.value();

  /// Queda guardado hasta confirmar la baja, por si se salio sin internet.
  static const String _registeredKey = 'torogo_push_registrado';

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// El pedido cuyo chat esta en pantalla: ahi no hace falta avisar.
  int? openChat;

  /// Tocaron el aviso de un pedido.
  void Function(int orderId)? onOpened;

  /// Las apps del restaurante y del motorizado vuelven a su lista de pedidos.
  final ValueNotifier<int> showOrders = ValueNotifier<int>(0);

  /// Se puede llamar de nuevo si fallo, por ejemplo por falta de internet.
  Future<void> register() => _queue = _queue.then((_) => _register());

  Future<void> _register() async {
    if (!_supported || _active) {
      return;
    }
    try {
      await Firebase.initializeApp();
      await _listen();
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_registeredKey, true);
      // Contesta por onRegistered, tambien si el telefono ya estaba registrado.
      await FirebaseMessaging.instance.register();
    } catch (error) {
      debugPrint('Avisos: no se pudo registrar el telefono ($error)');
    }
  }

  /// No hay sesion: este telefono no recibe mas avisos.
  ///
  /// El servidor lo olvida al cerrar la sesion, pero sin internet no se entera.
  /// Por eso la baja se hace tambien en Firebase y se reintenta al abrir la app.
  Future<void> unregister() {
    _session++;
    _active = false;
    return _queue = _queue.then((_) => _unregister());
  }

  Future<void> _unregister() async {
    if (!_supported) {
      return;
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_registeredKey) != true) {
        return;
      }
      await Firebase.initializeApp();
      await FirebaseMessaging.instance.unregister();
      await prefs.remove(_registeredKey);
    } catch (error) {
      debugPrint('Avisos: no se pudo dar de baja el telefono ($error)');
    }
  }

  Future<void> _listen() async {
    if (_listening) {
      return;
    }
    _listening = true;

    FirebaseMessaging.instance.onRegistered.listen(_save);
    FirebaseMessaging.onMessageOpenedApp.listen(_open);
    FirebaseMessaging.onMessage.listen(_showWhenOpen);

    // La app estaba cerrada y se abrio con el aviso.
    final RemoteMessage? first = await FirebaseMessaging.instance
        .getInitialMessage();
    if (first != null) {
      _open(first);
    }
  }

  Future<void> _save(String fid) async {
    final int session = _session;
    try {
      final api = await Session(AuthStorage()).client();
      await api.put('/device', body: <String, dynamic>{'fid': fid});
      if (session == _session) {
        _active = true;
      }
    } catch (error) {
      debugPrint('Avisos: el servidor no guardo el telefono ($error)');
    }
  }

  /// Los pedidos nuevos ya suenan por tiempo real: solo se muestran si se cayo.
  @visibleForTesting
  bool showsWhenOpen({
    required bool whenOpen,
    required String? tag,
    required bool live,
  }) => (whenOpen || !live) && tag != 'mensaje-$openChat';

  /// Con la app en pantalla Android no muestra el aviso: se lo da a la app.
  void _showWhenOpen(RemoteMessage message) {
    final int? orderId = int.tryParse('${message.data['order_id']}');
    final RemoteNotification? notice = message.notification;
    final String? tag = notice?.android?.tag;
    if (orderId == null ||
        notice == null ||
        !showsWhenOpen(
          whenOpen: message.data['when_open'] == '1',
          tag: tag,
          live: Realtime.instance.isConnected,
        )) {
      return;
    }
    Notifications.instance
        .fromPush(
          orderId: orderId,
          channelId: notice.android?.channelId,
          tag: tag,
          title: notice.title ?? '',
          body: notice.body ?? '',
        )
        .ignore();
  }

  void _open(RemoteMessage message) {
    final int? orderId = int.tryParse('${message.data['order_id']}');
    if (orderId != null) {
      onOpened?.call(orderId);
    }
  }
}
