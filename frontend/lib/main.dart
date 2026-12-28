import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/api_client.dart';
import 'core/auth_storage.dart';
import 'core/push.dart';
import 'core/theme.dart';
import 'features/auth/auth_repository.dart';
import 'features/auth/login_screen.dart';
import 'features/cliente/home/home_screen.dart';
import 'features/cliente/pedido/order_tracking_screen.dart';
import 'features/motorizado/courier_screen.dart';
import 'features/restaurante/restaurante_shell.dart';
import 'models/user.dart';

void main() {
  // ProviderScope es lo que hace funcionar a Riverpod: guarda el estado
  // compartido (el carrito) por encima de todas las pantallas. Sin esto, cada
  // pantalla que pidiera el carrito recibiria uno nuevo y vacio.
  runApp(const ProviderScope(child: ToroGoApp(browseFirst: kIsWeb)));
}

/// Permiten volver al login y avisar desde fuera del arbol de widgets
/// (cuando el backend responde 401 en cualquier pantalla).
final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> _messengerKey =
    GlobalKey<ScaffoldMessengerState>();

class ToroGoApp extends StatelessWidget {
  const ToroGoApp({this.browseFirst = false, super.key});

  /// En la web se entra viendo restaurantes; la cuenta se pide al pedir.
  final bool browseFirst;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ToroGo',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      theme: AppTheme.light(),
      // En la compu, las filas de fotos también se arrastran con el mouse.
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: PointerDeviceKind.values.toSet(),
      ),
      // «Atrás», «Copiar», los calendarios: lo que escribe Flutter solo.
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // US y no SV: es el español latino que trae la hora con AM/PM.
      supportedLocales: const [Locale('es', 'US')],
      home: _Startup(browseFirst: browseFirst),
    );
  }
}

/// Con que pantalla arranca la app.
enum _Start { loading, login, home, restaurantMenu, courier }

/// Decide la pantalla inicial y controla la sesion.
///
///   Con token guardado -> la pantalla de SU perfil
///   Sin token          -> Login (y desde ahi se puede explorar sin cuenta)
///
/// El PERFIL manda: un cliente entra al catalogo, un restaurante a su panel de
/// pedidos, y un motorizado a su dia. El admin todavia no tiene pantalla
/// propia, asi que cae en el Home — que es publico y no rompe nada.
class _Startup extends StatefulWidget {
  const _Startup({required this.browseFirst});

  final bool browseFirst;

  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  _Start _start = _Start.loading;

  /// Distinto de "hay token": alguien puede estar en el Home SIN cuenta,
  /// porque entro con "Explorar sin cuenta". En ese caso no hay sesion
  /// que cerrar y el boton de salir no debe aparecer.
  bool _authenticated = false;

  /// Al volver a la app se reintenta, por si al entrar o salir no habia internet.
  late final AppLifecycleListener _lifecycle;

  /// El valor 'restaurant' es el mismo que manda la API en `user.role`
  /// (UserRole::Restaurant en el backend). Si alla cambia, cambia aqui.
  static const String _restaurantRole = 'restaurant';

  /// Idem con 'courier'.
  static const String _courierRole = 'courier';

  /// A que pantalla entra una sesion ya iniciada.
  ///
  /// Los tres perfiles con pantalla propia van cada uno a la suya. El admin
  /// todavia no tiene, asi que cae en el Home — que es publico y no rompe nada.
  static _Start _startFor(String? role) {
    return switch (role) {
      _restaurantRole => _Start.restaurantMenu,
      _courierRole => _Start.courier,
      _ => _Start.home,
    };
  }

  @override
  void initState() {
    super.initState();
    ApiClient.onUnauthorized = _sessionExpired;
    Push.instance.onOpened = _openOrder;
    _lifecycle = AppLifecycleListener(onResume: _syncPhone);
    _check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    Push.instance.onOpened = null;
    ApiClient.onUnauthorized = null;
    super.dispose();
  }

  void _syncPhone() {
    unawaited(
      _authenticated ? Push.instance.register() : Push.instance.unregister(),
    );
  }

  /// Tocaron un aviso: el cliente ve su pedido y los otros dos, su lista.
  void _openOrder(int orderId) {
    if (!_authenticated) {
      return;
    }
    if (_start != _Start.home) {
      // Sin cerrar lo que haya encima: podria ser un plato a medio editar.
      Push.instance.showOrders.value++;
      return;
    }

    if (Push.instance.openChat == orderId) {
      return; // Ya esta leyendo ese chat.
    }

    final NavigatorState? navigator = _navigatorKey.currentState;
    String? current;
    navigator?.popUntil((Route<dynamic> route) {
      current = route.settings.name;
      return true; // Solo mira cual esta arriba, no cierra ninguna.
    });
    final Route<void> tracking = OrderTrackingScreen.route(orderId);
    if (current != tracking.settings.name) {
      navigator?.push(tracking);
    }
  }

  /// El token vencio o el administrador lo revoco: se borra la sesion local
  /// (sin llamar a /logout, que tambien daria 401) y se vuelve al login.
  Future<void> _sessionExpired() async {
    if (!_authenticated) {
      return;
    }
    _authenticated = false;
    unawaited(Push.instance.unregister());
    await AuthStorage().clear();
    if (!mounted) {
      return;
    }
    _navigatorKey.currentState?.popUntil(
      (Route<dynamic> route) => route.isFirst,
    );
    setState(() => _start = _Start.login);
    _messengerKey.currentState?.showSnackBar(
      const SnackBar(content: Text('Tu sesión venció. Volvé a entrar.')),
    );
  }

  Future<void> _check() async {
    final AuthStorage storage = AuthStorage();
    final String? token = await storage.readToken();
    final String? role = await storage.readRole();

    if (!mounted) {
      return;
    }

    final bool hasSession = token != null && token.isNotEmpty;

    setState(() {
      _authenticated = hasSession;
      _start = hasSession
          ? _startFor(role)
          : widget.browseFirst
          ? _Start.home
          : _Start.login;
    });
    _syncPhone();
  }

  /// Cierra la sesion: revoca el token en el backend y borra el local.
  Future<void> _logout() async {
    // Antes de llamar a /logout: si el token ya vencio, su 401 no debe
    // mostrar «Tu sesión venció» a quien eligio salir.
    _authenticated = false;
    unawaited(Push.instance.unregister());
    await AuthRepository(ApiClient(), AuthStorage()).logout();

    if (!mounted) {
      return;
    }

    setState(() {
      _authenticated = false;
      _start = _Start.login;
    });
  }

  @override
  Widget build(BuildContext context) {
    switch (_start) {
      case _Start.loading:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));

      case _Start.home:
        return HomeScreen(
          onLogout: _authenticated ? _logout : null,
          onLogin: () => setState(() => _start = _Start.login),
        );

      case _Start.restaurantMenu:
        // La app del restaurante ahora tiene pestanas (Pedidos / Mi menu):
        // antes caia directo en el menu y no habia de donde salir.
        return RestauranteShell(onLogout: _authenticated ? _logout : null);

      case _Start.courier:
        // La app del motorizado: disponibilidad, pedidos cerca, y los botones
        // de recoger y entregar.
        return CourierScreen(onLogout: _authenticated ? _logout : null);

      case _Start.login:
        return LoginScreen(
          onAuthenticated: (User user) {
            setState(() {
              _authenticated = true;
              _start = _startFor(user.role);
            });
            _syncPhone();
          },
          onSkip: () => setState(() {
            _authenticated = false;
            _start = _Start.home;
          }),
        );
    }
  }
}
