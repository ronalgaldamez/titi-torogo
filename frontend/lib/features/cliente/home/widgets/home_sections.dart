import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api_client.dart';
import '../../../../core/app_icons.dart';
import '../../../../core/links.dart';
import '../../../../core/theme.dart';
import '../../../../core/widgets/torogo_wordmark.dart';
import '../../../../models/order.dart';
import '../../../../models/restaurant.dart';
import '../../../shared/help_screen.dart';
import '../../carrito/cart.dart';
import '../../carrito/cart_bar.dart';
import '../../carrito/cart_provider.dart';
import '../../pedido/order_presentation.dart';
import '../../restaurante/restaurant_detail_repository.dart';
import 'restaurant_card.dart';

/// La tira de arriba: como va el pedido en curso.
class ActiveOrderStrip extends StatelessWidget {
  const ActiveOrderStrip({
    required this.orders,
    required this.onTap,
    super.key,
  });

  final List<Order> orders;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final first = orders.first;
    final (title, detail) = orders.length > 1
        ? ('Tenés ${orders.length} pedidos en curso', null)
        : (OrderPresentation.headline(first), first.restaurant.name);
    return Material(
      color: const Color(0xFFFDF1EE),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE9B4A9)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.circle, size: 10, color: AppTheme.coral),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (detail != null) TextSpan(text: ' · $detail'),
                    ],
                  ),
                  style: const TextStyle(color: AppTheme.ink, fontSize: 14),
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Ver',
                style: TextStyle(
                  color: Color(0xFFB53A22),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// El ultimo pedido entregado de cada restaurante que ahora esta abierto.
List<(Order, Restaurant)> ordersToRepeat(
  List<Order> delivered,
  List<Restaurant> open,
) {
  final places = {for (final restaurant in open) restaurant.id: restaurant};
  return [
    for (final order in delivered)
      if (places.remove(order.restaurant.id) case final Restaurant place)
        (order, place),
  ].take(5).toList();
}

/// «Pedir de nuevo»: arma el carrito con lo que ya pidio y abre el pago.
class ReorderCard extends ConsumerStatefulWidget {
  const ReorderCard({
    required this.order,
    required this.restaurant,
    required this.latitude,
    required this.longitude,
    this.onLogin,
    super.key,
  });

  /// Si la sesión venció, el pago manda a «Entrar».
  final VoidCallback? onLogin;
  final Order order;
  final Restaurant restaurant;
  final double latitude;
  final double longitude;

  @override
  ConsumerState<ReorderCard> createState() => _ReorderCardState();
}

class _ReorderCardState extends ConsumerState<ReorderCard> {
  bool _busy = false;

  Future<void> _repeat() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    try {
      // Se arma con el menu de HOY: el precio pudo cambiar o el plato faltar.
      final detail = await RestaurantDetailRepository(ApiClient()).load(
        widget.restaurant.id,
        latitude: widget.latitude,
        longitude: widget.longitude,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      // Mientras cargaba se fue a otra pantalla: no se le abre el carrito encima.
      if (ModalRoute.of(context)?.isCurrent == false) return;
      final restaurant = detail.restaurant;
      if (!restaurant.isOpen) {
        return say('${restaurant.name} acaba de cerrar.');
      }
      final today = {
        for (final category in detail.categories)
          for (final product in category.products) product.id: product,
      };
      final items = [
        for (final item in widget.order.items)
          if (today[item.productId] case final product?)
            CartItem(product: product, quantity: item.quantity),
      ];
      if (items.isEmpty) {
        return say('Hoy no hay esos platos en ${restaurant.name}.');
      }
      final current = ref.read(cartProvider);
      if (current.isNotEmpty &&
          !await confirmReplaceCart(
            context,
            current,
            restaurantId: restaurant.id,
            restaurantName: restaurant.name,
          )) {
        return;
      }
      if (!mounted) return;
      await ref
          .read(cartProvider.notifier)
          .restore(
            Cart(
              restaurantId: restaurant.id,
              restaurantName: restaurant.name,
              items: items,
            ),
          );
      if (!mounted) return;
      final missing = widget.order.items.length - items.length;
      if (missing > 0) {
        say(
          missing == 1
              ? 'Un plato de ese pedido no está disponible hoy.'
              : '$missing platos de ese pedido no están disponibles hoy.',
        );
      }
      await openCheckout(context, canAddMore: false, onLogin: widget.onLogin);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (ModalRoute.of(context)?.isCurrent != false) say(error.message);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Pedir otra vez en ${widget.restaurant.name}',
    child: SizedBox(
      width: 280,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE3E5E8)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _busy ? null : _repeat,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 56,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: RestaurantCover(restaurant: widget.restaurant),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.restaurant.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          for (final item in widget.order.items)
                            '${item.quantity} ${item.name}',
                        ].join(', '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.inkMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppTheme.fill,
                    shape: BoxShape.circle,
                  ),
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(AppIcons.reorder, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// El final del Inicio: vender, repartir y los enlaces de ToroGo.
class HomeFooter extends StatelessWidget {
  const HomeFooter({super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: const [
            Expanded(
              child: _JoinCard(
                icon: AppIcons.store,
                title: '¿Tenés un negocio?',
                text: 'Vendé con ToroGo en tu zona.',
                action: 'Quiero vender',
                background: AppTheme.brandNavy,
                foreground: Colors.white,
                accent: AppTheme.brandYellow,
              ),
            ),
            Expanded(
              child: _JoinCard(
                icon: AppIcons.motorcycle,
                title: '¿Tenés moto?',
                text: 'Ganá repartiendo con ToroGo.',
                action: 'Quiero repartir',
                background: Color(0xFFFFF4C9),
                foreground: AppTheme.brandNavy,
                accent: AppTheme.brandNavy,
              ),
            ),
          ],
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Divider(height: 1, color: AppTheme.line),
      ),
      const ToroGoWordmark(),
      const SizedBox(height: 6),
      const Text(
        'Delivery de Chalatenango, hecho en El Salvador',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppTheme.inkMuted, fontSize: 13),
      ),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const HelpScreen()),
            ),
            child: const Text('Ayuda'),
          ),
          for (final (title, document) in const [
            ('Términos', 'terminos'),
            ('Privacidad', 'privacidad'),
          ])
            TextButton(
              onPressed: () => openInfoPage(context, document),
              child: Text(title),
            ),
        ],
      ),
    ],
  );
}

class _JoinCard extends StatelessWidget {
  const _JoinCard({
    required this.icon,
    required this.title,
    required this.text,
    required this.action,
    required this.background,
    required this.foreground,
    required this.accent,
  });

  final IconData icon;
  final String title;
  final String text;
  final String action;
  final Color background;
  final Color foreground;
  final Color accent;

  @override
  Widget build(BuildContext context) => Material(
    color: background,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => openSupportMail(context, subject: '$action con ToroGo'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: accent, size: 28),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                color: foreground,
                fontSize: 16,
                height: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              text,
              style: TextStyle(
                color: foreground.withValues(alpha: .82),
                fontSize: 13,
                height: 1.35,
              ),
            ),
            const Spacer(),
            const SizedBox(height: 12),
            Text(
              '$action →',
              semanticsLabel: action,
              style: TextStyle(
                color: accent,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
