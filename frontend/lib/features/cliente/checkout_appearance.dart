import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets/torogo_wordmark.dart';

AppBar checkoutAppBar({bool back = true, List<Widget>? actions}) => AppBar(
  automaticallyImplyLeading: back,
  centerTitle: true,
  title: const ToroGoWordmark(),
  actions: actions,
);

class CheckoutHeading extends StatelessWidget {
  const CheckoutHeading(this.title, {this.caption, super.key});

  final String title;
  final String? caption;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (caption case final caption?) ...[
        Text(
          caption.toUpperCase(),
          style: const TextStyle(
            color: AppTheme.inkMuted,
            fontSize: 11,
            letterSpacing: 1.8,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
      ],
      Text(
        title,
        style: const TextStyle(
          color: AppTheme.ink,
          fontSize: 26,
          height: 1.15,
          letterSpacing: -.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );
}

class CheckoutAction extends StatelessWidget {
  const CheckoutAction(
    this.label, {
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
    this.loading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  final bool loading;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
    child: loading
        ? const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(icon, size: 20),
            ],
          ),
  );
}

class CheckoutThumbnail extends StatelessWidget {
  const CheckoutThumbnail(this.url, {this.size = 64, super.key});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    const placeholder = ColoredBox(
      color: AppTheme.fill,
      child: Center(
        child: Icon(Icons.restaurant_rounded, color: AppTheme.inkMuted),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox.square(
        dimension: size,
        child: url == null || url.isEmpty
            ? placeholder
            : Image(
                // En la web no se achica: así el navegador puede mostrar la
                // foto aunque venga de otro servidor.
                image: kIsWeb
                    ? NetworkImage(
                        url,
                        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                      )
                    : ResizeImage(
                        NetworkImage(url),
                        width: pixels,
                        height: pixels,
                        policy: ResizeImagePolicy.fit,
                      ),
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
