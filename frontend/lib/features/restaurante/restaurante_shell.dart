import 'package:flutter/material.dart';

import '../../core/push.dart';
import '../../models/restaurant.dart';
import 'dashboard/dashboard_screen.dart';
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
    return Scaffold(
      // IndexedStack y no un switch: asi cada pestana conserva su scroll y su
      // estado cuando el restaurante va y vuelve.
      body: IndexedStack(
        index: _tab,
        children: <Widget>[
          OrdersScreen(
            restaurant: _restaurant,
            onStatus: () => setState(() => _tab = 2),
          ),
          const RestaurantMenuScreen(),
          DashboardScreen(
            onRestaurant: (value) => setState(() => _restaurant = value),
            onLogout: widget.onLogout,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (int index) => setState(() => _tab = index),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.shopping_bag_outlined),
            selectedIcon: Icon(Icons.shopping_bag_rounded),
            label: 'Pedidos',
          ),
          NavigationDestination(
            icon: Icon(Icons.restaurant_menu_rounded),
            label: 'Mi menú',
          ),
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront_rounded),
            label: 'Mi local',
          ),
        ],
      ),
    );
  }
}
