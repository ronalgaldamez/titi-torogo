import 'package:flutter/material.dart';

import '../../core/app_icons.dart';
import '../../core/push.dart';
import '../../core/widgets/bottom_bar.dart';
import '../../core/widgets/web_layout.dart';
import '../../models/restaurant.dart';
import 'dashboard/dashboard_screen.dart';
import 'local_web.dart';
import 'menu/restaurant_menu_screen.dart';
import 'pedidos/orders_screen.dart';

/// La app del restaurante: pedidos, menu y el estado del local.
///
/// La biblia le da 10 pantallas al restaurante, y la barra de abajo es lo que
/// las va a ordenar a medida que se agreguen (historial, perfil).
class RestauranteShell extends StatefulWidget {
  const RestauranteShell({required this.onLogout, super.key});

  final VoidCallback? onLogout;

  @override
  State<RestauranteShell> createState() => _RestauranteShellState();
}

class _RestauranteShellState extends State<RestauranteShell> {
  /// Arranca en PEDIDOS y no en el menu, a proposito: lo que el restaurante
  /// viene a mirar todo el dia es si entro algo, no su propia carta.
  int _tab = 0;

  /// Lo carga «Mi local» y se muestra también en Pedidos.
  Restaurant? _restaurant;

  /// Los que esperan respuesta, para el menú de la computadora.
  int _newOrders = 0;

  static const _items = [
    (AppIcons.bag, 'Pedidos'),
    (AppIcons.food, 'Mi menú'),
    (AppIcons.store, 'Mi local'),
  ];

  @override
  void initState() {
    super.initState();
    Push.instance.showOrders.addListener(_showOrders);
  }

  @override
  void dispose() {
    Push.instance.showOrders.removeListener(_showOrders);
    super.dispose();
  }

  void _showOrders() => setState(() => _tab = 0);

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    void select(int index) => setState(() => _tab = index);
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide)
            LocalSideMenu(
              selected: _tab,
              onSelected: select,
              items: _items,
              newOrders: _newOrders,
              restaurant: _restaurant,
            ),
          Expanded(
            // Con llave: al cambiar el tamaño de la ventana no se pierde nada.
            key: const ValueKey('local-tabs'),
            child: Center(
              child: ConstrainedBox(
                // En pantallas enormes tampoco se estira.
                constraints: const BoxConstraints(maxWidth: 1376),
                // IndexedStack y no un switch: asi cada pestana conserva su
                // scroll y su estado cuando el restaurante va y vuelve.
                child: IndexedStack(
                  index: _tab,
                  children: <Widget>[
                    OrdersScreen(
                      restaurant: _restaurant,
                      onStatus: () => select(2),
                      onNewOrders: (count) =>
                          setState(() => _newOrders = count),
                    ),
                    const RestaurantMenuScreen(),
                    DashboardScreen(
                      onRestaurant: (value) =>
                          setState(() => _restaurant = value),
                      onLogout: widget.onLogout,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : BottomBar(selected: _tab, onSelected: select, items: _items),
    );
  }
}
