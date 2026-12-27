import 'package:flutter/material.dart';

import '../../../models/order.dart';

/// La fecha y el icono de estado de un pedido, para las tres apps.
class OrderPresentation {
  static String date(DateTime value) {
    String two(int value) => value.toString().padLeft(2, '0');
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    return '${two(value.day)}/${two(value.month)}/${value.year} · '
        '$hour:${two(value.minute)} ${value.hour < 12 ? 'AM' : 'PM'}';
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
    'pending' => Icons.schedule_outlined,
    'accepted' || 'preparing' => Icons.soup_kitchen_outlined,
    'ready' => Icons.shopping_bag_outlined,
    'picked_up' => Icons.delivery_dining_outlined,
    'delivered' => Icons.check_circle_outline,
    _ => Icons.cancel_outlined,
  };
}
