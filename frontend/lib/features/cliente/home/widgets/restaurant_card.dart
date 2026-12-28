import 'package:flutter/material.dart';

import '../../../../core/theme.dart';
import '../../../../models/restaurant.dart';

/// Fila de restaurante de la lista del Inicio: foto cuadrada a la izquierda,
/// nombre, datos de entrega y su estado. Un cerrado se ve apagado.
class RestaurantCard extends StatelessWidget {
  const RestaurantCard({required this.restaurant, this.onTap, super.key});

  final Restaurant restaurant;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final closed = !restaurant.isOpen;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 72,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  // Solo la foto se apaga: el texto conserva su contraste.
                  child: Opacity(
                    opacity: closed ? .5 : 1,
                    child: RestaurantCover(restaurant: restaurant),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      restaurant.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _details(restaurant),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.inkMuted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 10,
                      children: [
                        if (restaurant.deliveryFee != null)
                          Text(
                            'Envío \$${restaurant.deliveryFee}',
                            style: const TextStyle(
                              color: AppTheme.ink,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (closed || restaurant.isBusy)
                          Text(
                            closed ? 'Cerrado' : 'Mucha demanda',
                            style: TextStyle(
                              color: closed ? AppTheme.ink : AppTheme.warning,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta grande del carrusel "Listos más rápido".
class RestaurantFeatureCard extends StatelessWidget {
  const RestaurantFeatureCard({
    required this.restaurant,
    this.onTap,
    this.width = 250,
    super.key,
  });

  final double width;
  final Restaurant restaurant;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: width * .52,
                width: double.infinity,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RestaurantCover(restaurant: restaurant),
                      Positioned(
                        left: 10,
                        bottom: 10,
                        child: PhotoTag(restaurant.preparationTimeLabel),
                      ),
                      if (restaurant.isBusy)
                        const Positioned(
                          left: 10,
                          top: 10,
                          child: PhotoTag(
                            'Mucha demanda',
                            background: Color(0xFFFFF4D6),
                            color: Color(0xFF7A5300),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                restaurant.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  if (restaurant.foodCategories.isNotEmpty)
                    restaurant.foodCategories.first.name,
                  if (restaurant.deliveryFee != null)
                    'Envío \$${restaurant.deliveryFee}',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppTheme.inkMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Portada (o logo) del restaurante, con la inicial sobre un tono suave si
/// no tiene imagen o si la imagen falla.
class RestaurantCover extends StatelessWidget {
  const RestaurantCover({required this.restaurant, super.key});

  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final cover = AppTheme.coverFor(restaurant.id);
    final fallback = ColoredBox(
      color: cover.first,
      child: Center(
        child: Text(
          restaurant.name.isEmpty
              ? '?'
              : restaurant.name.characters.first.toUpperCase(),
          style: TextStyle(
            color: cover.last,
            fontSize: 28,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
    final url = restaurant.coverUrl ?? restaurant.logoUrl;
    if (url == null || url.isEmpty) return fallback;
    return ColoredBox(
      color: Colors.white,
      child: Image.network(
        url,
        // Al filtrar, la fila se reusa: sin esto queda la foto del local anterior.
        key: ValueKey(restaurant.id),
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
        fit: restaurant.coverUrl != null ? BoxFit.cover : BoxFit.contain,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

String _details(Restaurant restaurant) => [
  if (restaurant.foodCategories.isNotEmpty)
    restaurant.foodCategories.map((c) => c.name).join(', ')
  else
    restaurant.description ?? restaurant.address,
  restaurant.preparationTimeLabel,
  if (restaurant.distanceKm != null)
    '${restaurant.distanceKm!.toStringAsFixed(1)} km',
].join(' · ');

/// Etiqueta corta sobre una foto.
class PhotoTag extends StatelessWidget {
  const PhotoTag(
    this.text, {
    this.background = Colors.white,
    this.color = AppTheme.ink,
    super.key,
  });

  final String text;
  final Color background;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}
