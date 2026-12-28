import 'package:flutter/material.dart';

import '../../../core/app_icons.dart';
import '../../../core/theme.dart';
import '../../../models/product.dart';
import '../../../models/restaurant.dart';

/// Portada grande con el logo montado sobre la hoja blanca. Vive dentro de la
/// barra que se encoge al bajar, por eso todo se ancla desde abajo.
class RestaurantProfileCover extends StatelessWidget {
  const RestaurantProfileCover({
    required this.restaurant,
    this.imageUrl,
    super.key,
  });

  static const double height = 312;

  final Restaurant restaurant;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(bottom: 30, child: _RestaurantPhoto(imageUrl)),
      const Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: 58,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
        ),
      ),
      Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          // Deja lugar para la sombra: la barra recorta lo que se sale.
          padding: const EdgeInsets.only(bottom: 12),
          child: _RestaurantLogo(restaurant),
        ),
      ),
    ],
  );
}

class _RestaurantPhoto extends StatelessWidget {
  const _RestaurantPhoto(this.imageUrl);

  final String? imageUrl;

  @override
  Widget build(BuildContext context) => imageUrl == null
      ? _fallback()
      : Image.network(
          imageUrl!,
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => _fallback(),
        );

  Widget _fallback() => Image.asset(
    'assets/home-pupusas.webp',
    fit: BoxFit.cover,
    excludeFromSemantics: true,
  );
}

class _RestaurantLogo extends StatelessWidget {
  const _RestaurantLogo(this.restaurant);

  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) => Container(
    width: 92,
    height: 92,
    padding: const EdgeInsets.all(4),
    decoration: const BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(
          color: Color(0x24000000),
          blurRadius: 10,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: ClipOval(
      child: restaurant.logoUrl?.isNotEmpty ?? false
          ? Image.network(
              restaurant.logoUrl!,
              webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => _initial(),
            )
          : _initial(),
    ),
  );

  Widget _initial() => ColoredBox(
    color: AppTheme.coverFor(restaurant.id).first,
    child: Center(
      child: Text(
        restaurant.name.isEmpty
            ? '?'
            : restaurant.name.characters.first.toUpperCase(),
        style: const TextStyle(
          color: AppTheme.ink,
          fontSize: 32,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

/// Portada, logo y datos en computadora, alineados a la izquierda.
class RestaurantWideHeader extends StatelessWidget {
  const RestaurantWideHeader({
    required this.restaurant,
    required this.imageUrl,
    required this.onInfo,
    super.key,
  });

  final Restaurant restaurant;
  final String? imageUrl;
  final VoidCallback onInfo;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(height: 240, child: _RestaurantPhoto(imageUrl)),
      ),
      const SizedBox(height: 18),
      Row(
        spacing: 18,
        children: [
          _RestaurantLogo(restaurant),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  restaurant.name,
                  style: const TextStyle(
                    fontSize: 32,
                    height: 1.15,
                    letterSpacing: -.8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    if (!restaurant.isOpen)
                      'Cerrado'
                    else if (restaurant.isBusy)
                      'Abierto, con mucha demanda'
                    else
                      'Abierto',
                    'Preparación ${restaurant.preparationTimeLabel}',
                    if (restaurant.deliveryFee != null)
                      'Envío \$${restaurant.deliveryFee}',
                  ].join(' · '),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onInfo, child: const Text('Ver información')),
        ],
      ),
    ],
  );
}

/// Nombre y datos del local, centrados y en pocas líneas.
class RestaurantProfileHeader extends StatelessWidget {
  const RestaurantProfileHeader({
    required this.restaurant,
    required this.onInfo,
    super.key,
  });
  final Restaurant restaurant;
  final VoidCallback onInfo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
    child: Column(
      children: [
        Text(
          restaurant.name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppTheme.ink,
            fontSize: 26,
            height: 1.15,
            letterSpacing: -.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (restaurant.description?.isNotEmpty ?? false) ...[
          const SizedBox(height: 6),
          Text(
            restaurant.description!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.inkMuted,
              fontSize: 14,
              height: 1.4,
            ),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 14,
          runSpacing: 6,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.circle,
                  size: 9,
                  color: restaurant.isOpen
                      ? AppTheme.success
                      : AppTheme.inkMuted,
                ),
                const SizedBox(width: 6),
                _fact(restaurant.isOpen ? 'Abierto' : 'Cerrado'),
              ],
            ),
            _fact('Preparación ${restaurant.preparationTimeLabel}'),
            if (restaurant.deliveryFee != null)
              _fact('Envío \$${restaurant.deliveryFee}'),
          ],
        ),
        if (!restaurant.isOpen || restaurant.isBusy)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              restaurant.isOpen
                  ? 'Mucha demanda: puede tardar más.'
                  : 'Está cerrado en este momento.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.warning,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        TextButton(
          onPressed: onInfo,
          child: Text(
            restaurant.distanceKm == null
                ? 'Ver información'
                : 'A ${restaurant.distanceKm} km de vos · Ver información',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    ),
  );

  Widget _fact(String text) => Text(
    text,
    style: const TextStyle(
      color: AppTheme.ink,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
  );
}

/// Platos destacados de la carta, en fotos grandes que se deslizan.
class RestaurantPhotoRow extends StatelessWidget {
  const RestaurantPhotoRow({
    required this.products,
    required this.onOpen,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    super.key,
  });
  final EdgeInsets padding;
  final List<Product> products;
  final ValueChanged<Product> onOpen;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: padding,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 14,
      children: [
        for (final product in products)
          SizedBox(
            width: 220,
            child: InkWell(
              key: ValueKey('menu-photo-${product.id}'),
              onTap: () => onOpen(product),
              borderRadius: BorderRadius.circular(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      _ProductPhoto(product: product, size: 220, height: 200),
                      if (product.hasDiscount)
                        const Positioned(top: 10, left: 10, child: _OfferTag()),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  ProductPrice(product: product),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class _OfferTag extends StatelessWidget {
  const _OfferTag();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      color: AppTheme.coralDeep,
      borderRadius: BorderRadius.all(Radius.circular(8)),
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(
        'Oferta',
        style: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

/// Los platos de una categoría, uno por fila. La fila crece con el texto.
class RestaurantProductList extends StatelessWidget {
  const RestaurantProductList({
    required this.products,
    required this.onOpen,
    super.key,
  });
  final List<Product> products;
  final ValueChanged<Product> onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Dos columnas solo si cada plato conserva lugar para su texto.
      final two = box.maxWidth >= 600;
      return Wrap(
        spacing: 28,
        children: [
          for (final product in products)
            SizedBox(
              width: two ? (box.maxWidth - 28) / 2 : box.maxWidth,
              child: _row(product),
            ),
        ],
      );
    },
  );

  Widget _row(Product product) => Tooltip(
    message: 'Ver ${product.name} y agregar',
    child: InkWell(
      key: ValueKey('menu-product-${product.id}'),
      onTap: () => onOpen(product),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTheme.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (product.description?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 4),
                    Text(
                      product.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.inkMuted,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  ProductPrice(product: product),
                ],
              ),
            ),
            const SizedBox(width: 16),
            _ProductPhoto(product: product, size: 104, height: 104),
          ],
        ),
      ),
    ),
  );
}

/// Precio vigente y, si hay oferta, el normal tachado al lado.
class ProductPrice extends StatelessWidget {
  const ProductPrice({required this.product, this.fontSize = 15, super.key});
  final Product product;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        '\$${product.price}',
        style: TextStyle(
          color: AppTheme.ink,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
      if (product.hasDiscount)
        Text(
          '\$${product.regularPrice}',
          semanticsLabel: 'Antes \$${product.regularPrice}',
          style: const TextStyle(
            color: AppTheme.inkMuted,
            fontSize: 13,
            decoration: TextDecoration.lineThrough,
          ),
        ),
    ],
  );
}

class _ProductPhoto extends StatelessWidget {
  const _ProductPhoto({
    required this.product,
    required this.size,
    required this.height,
  });
  final Product product;
  final double size;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: height,
    child: Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: product.imageUrl?.isNotEmpty ?? false
              ? Image.network(
                  product.imageUrl!,
                  webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => _placeholder(),
                )
              : _placeholder(),
        ),
        Positioned(
          right: 6,
          bottom: 6,
          child: Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x29000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(AppIcons.add, size: 20, color: AppTheme.ink),
          ),
        ),
      ],
    ),
  );

  Widget _placeholder() => ColoredBox(
    color: AppTheme.coverFor(product.id).first,
    child: const Icon(AppIcons.food, size: 32, color: AppTheme.inkMuted),
  );
}
