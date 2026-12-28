import 'package:flutter/material.dart';

import '../../../core/app_icons.dart';
import '../../../models/order.dart';

/// La fecha y el icono de estado de un pedido, para las tres apps.
class OrderPresentation {
  static String date(DateTime value) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(value.day)}/${two(value.month)}/${value.year} · ${time(value)}';
  }

  static String time(DateTime value) =>
      '${value.hour % 12 == 0 ? 12 : value.hour % 12}:'
      '${value.minute.toString().padLeft(2, '0')} '
      '${value.hour < 12 ? 'AM' : 'PM'}';

  /// «12–18 min» y «Entre 7:36 y 7:42 PM». Null si esa hora ya pasó.
  static ({String wait, String clock})? arrival(
    OrderArrival? arrival,
    DateTime now,
  ) {
    if (arrival == null || !arrival.to.isAfter(now)) return null;
    int minutes(DateTime at) => (at.difference(now).inSeconds / 60).ceil();
    final from = minutes(arrival.from);
    final to = minutes(arrival.to);
    return from < 1
        ? (wait: 'Menos de $to min', clock: 'Antes de ${time(arrival.to)}')
        : (
            wait: '$from–$to min',
            clock: 'Entre ${time(arrival.from)} y ${time(arrival.to)}',
          );
  }

  /// Como va el pedido, dicho para el cliente.
  static String headline(Order order) => switch (order.status) {
    'pending' => 'Esperando al restaurante',
    'accepted' || 'preparing' => 'Preparando tu comida',
    'ready' => 'Tu comida está lista',
    'picked_up' => 'Va hacia tu dirección',
    'delivered' => '¡Buen provecho!',
    'cancelled' => 'Se canceló tu pedido',
    'rejected' => 'El restaurante no pudo',
    _ => order.statusLabel,
  };

  static IconData statusIcon(Order order) => switch (order.status) {
    'pending' => AppIcons.clock,
    'accepted' || 'preparing' => AppIcons.cooking,
    'ready' => AppIcons.bag,
    'picked_up' => AppIcons.motorcycle,
    'delivered' => AppIcons.done,
    _ => AppIcons.cancelled,
  };
}
