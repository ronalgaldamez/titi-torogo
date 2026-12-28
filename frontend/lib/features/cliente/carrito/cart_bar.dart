import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_icons.dart';
import '../../../core/theme.dart';
import '../pedido/checkout_screen.dart';
import '../restaurante/restaurant_detail_screen.dart';
import 'cart.dart';
import 'cart_provider.dart';

/// Abre el checkout. Sin cuenta puede volver pidiendo «Entrar»: lo atiende
/// [onLogin] o, si no viene, la pantalla de abajo (el Inicio).
Future<void> openCheckout(
  BuildContext context, {
  required bool canAddMore,
  VoidCallback? onLogin,
}) async {
  final navigator = Navigator.of(context);
  var result = await navigator.push<Object>(
    MaterialPageRoute<Object>(
      builder: (_) => CheckoutScreen(canAddMore: canAddMore),
    ),
  );
  // «Agregar más platos» sin la carta detrás: el carrito devuelve la carta.
  if (result is RestaurantDetailScreen) {
    final menu = result;
    result = await navigator.push<Object>(
      MaterialPageRoute<Object>(builder: (_) => menu),
    );
  }
  if (result != true || !context.mounted) return;
  onLogin == null ? Navigator.of(context).pop(true) : onLogin();
}

/// Pregunta si se vacia el carrito para empezar otro.
///
/// Se pregunta en vez de vaciarlo sin avisar porque el cliente puede haber
/// armado ese pedido con calma.
Future<bool> confirmReplaceCart(
  BuildContext context,
  Cart cart, {
  required int restaurantId,
  required String restaurantName,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: const Text('¿Empezar de nuevo?'),
      content: Text(
        cart.restaurantId == restaurantId
            ? 'Ya tenés platos de $restaurantName en el carrito. Los vamos a '
                  'cambiar por los de tu pedido anterior.'
            : 'Tu pedido es de ${cart.restaurantName ?? 'otro restaurante'}. '
                  'Para pedir en $restaurantName hay que vaciarlo, porque un '
                  'pedido va a un solo restaurante.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Vaciar y agregar'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// La barrita que aparece abajo cuando hay algo en el carrito.
///
/// Aparece SOLA cuando hay algo adentro, y desaparece cuando no: no ocupa
/// lugar en la pantalla si no hay nada que mostrar.
class CartBar extends ConsumerWidget {
  const CartBar({this.restaurantId, this.onLogin, super.key});

  final VoidCallback? onLogin;

  /// El restaurante cuya carta se esta mirando. null = no se sabe (o no
  /// importa, porque la barrita no esta dentro de una carta).
  ///
  /// Sirve para un caso concreto y molesto: el carrito es de UN restaurante, y
  /// si el cliente se mete a la carta de otro, la barrita le sigue mostrando el
  /// pedido viejo. Sin decir de quien es, toca "Ver pedido" creyendo que va a
  /// pedir lo que acaba de ver, y termina en el checkout del otro.
  final int? restaurantId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Cart cart = ref.watch(cartProvider);

    if (cart.isEmpty) {
      return const SizedBox.shrink();
    }

    final TextTheme text = Theme.of(context).textTheme;
    const foreground = Colors.white;

    final bool fromAnother =
        restaurantId != null &&
        cart.restaurantId != null &&
        cart.restaurantId != restaurantId;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Material(
          color: AppTheme.ink,
          borderRadius: BorderRadius.circular(AppRadius.image),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => openCheckout(
              context,
              canAddMore: restaurantId != null && !fromAnother,
              onLogin: onLogin,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: <Widget>[
                  const Icon(AppIcons.cart, color: foreground),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (fromAnother)
                          Text(
                            'Pedido de '
                            '${cart.restaurantName ?? 'otro restaurante'}',
                            style: text.labelSmall?.copyWith(
                              color: foreground,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        Text(
                          'Ver pedido',
                          style: text.titleSmall?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          cart.totalUnits == 1
                              ? '1 producto'
                              : '${cart.totalUnits} productos',
                          style: text.bodySmall?.copyWith(color: foreground),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        'Subtotal',
                        style: text.labelSmall?.copyWith(color: foreground),
                      ),
                      Text(
                        '\$${cart.subtotal}',
                        style: text.titleMedium?.copyWith(
                          color: foreground,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(AppIcons.chevronRight, color: foreground),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El carrito en la barra de la computadora.
class CartButton extends ConsumerWidget {
  const CartButton({required this.onLogin, super.key});

  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    if (cart.isEmpty) return const SizedBox.shrink();
    return FilledButton.icon(
      style: FilledButton.styleFrom(backgroundColor: AppTheme.ink),
      onPressed: () =>
          openCheckout(context, canAddMore: false, onLogin: onLogin),
      icon: const Icon(AppIcons.cart, size: 20),
      label: Text('${cart.totalUnits} · \$${cart.subtotal}'),
    );
  }
}
