import 'package:flutter/material.dart';

import '../../../../core/theme.dart';
import '../home_repository.dart';

/// La foto grande del Inicio que lleva a un restaurante.
class HomeBannerCard extends StatelessWidget {
  const HomeBannerCard({required this.banner, required this.onTap, super.key});

  final HomeBanner banner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ConstrainedBox(
      // En la computadora, el doble de ancho que de alto taparía la pantalla.
      constraints: BoxConstraints(
        minHeight: (constraints.maxWidth / 2).clamp(0, 300),
      ),
      // El lector de pantalla lee el título y el botón como una sola cosa.
      child: MergeSemantics(
        child: Material(
          color: AppTheme.navy,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            alignment: Alignment.bottomLeft,
            children: [
              // Si la foto no carga queda el fondo oscuro, y el título se lee igual.
              Positioned.fill(
                child: Image.network(
                  banner.imageUrl,
                  webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0xD9000000)],
                      stops: [.25, 1],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      banner.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      banner.restaurant.name,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ],
                ),
              ),
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: Semantics(button: true, child: InkWell(onTap: onTap)),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
