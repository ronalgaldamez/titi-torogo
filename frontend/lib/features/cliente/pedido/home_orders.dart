import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth_storage.dart';
import '../../../core/session.dart';
import '../../../models/order.dart';
import 'order_repository.dart';

Future<OrderRepository> _repository() async =>
    OrderRepository(await Session(AuthStorage()).client());

/// Los pedidos en curso, para la tira del Inicio.
///
/// Mientras haya alguno se vuelve a preguntar solo cada 30 segundos, y tambien
/// al volver a la app. Con otra pantalla encima, Riverpod lo pausa.
final activeOrdersProvider = FutureProvider.autoDispose<List<Order>>((
  ref,
) async {
  final life = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(life.dispose);
  final repository = await _repository();
  var again = true;
  try {
    final orders = await repository.loadActive();
    again = orders.isNotEmpty;
    return orders;
  } finally {
    if (again && ref.mounted) {
      final timer = Timer(const Duration(seconds: 30), () {
        // hidden: en la web, la pestaña que no se esta viendo.
        final state = WidgetsBinding.instance.lifecycleState;
        if (state != AppLifecycleState.paused &&
            state != AppLifecycleState.hidden) {
          ref.invalidateSelf();
        }
      });
      ref.onDispose(timer.cancel);
    }
  }
}, retry: (_, _) => null);

/// Los ultimos pedidos entregados, para «Pedir de nuevo».
final deliveredOrdersProvider = FutureProvider.autoDispose<List<Order>>(
  (ref) async => (await _repository()).loadDelivered(),
  retry: (_, _) => null,
);
