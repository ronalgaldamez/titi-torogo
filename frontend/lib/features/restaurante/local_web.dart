import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets/torogo_wordmark.dart';
import '../../models/restaurant.dart';
import '../shared/brand_widgets.dart';

/// El menú de la izquierda en computadora. En el celular va la barra de abajo.
class LocalSideMenu extends StatelessWidget {
  const LocalSideMenu({
    required this.selected,
    required this.onSelected,
    required this.items,
    required this.newOrders,
    required this.restaurant,
    super.key,
  });

  final int selected;
  final ValueChanged<int> onSelected;
  final List<(IconData, String)> items;
  final int newOrders;
  final Restaurant? restaurant;

  @override
  Widget build(BuildContext context) => Container(
    width: 232,
    decoration: const BoxDecoration(
      border: Border(right: BorderSide(color: AppTheme.line)),
    ),
    padding: const EdgeInsets.fromLTRB(16, 26, 16, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Se desliza si la ventana es baja; el estado queda siempre a la vista.
        Expanded(
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,

              children: [
                const Padding(
                  padding: EdgeInsets.only(left: 14, bottom: 22),
                  child: ToroGoWordmark(),
                ),
                for (final (index, (icon, label)) in items.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Semantics(
                      selected: index == selected,
                      child: TextButton(
                        key: ValueKey('local-side-$index'),
                        onPressed: () => onSelected(index),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          foregroundColor: index == selected
                              ? AppTheme.ink
                              : AppTheme.inkMuted,
                          backgroundColor: index == selected
                              ? AppTheme.fill
                              : null,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: TextStyle(
                            fontFamily: AppTheme.font,
                            fontSize: 16,
                            fontWeight: index == selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(icon, size: 22),
                            const SizedBox(width: 12),
                            Expanded(child: Text(label)),
                            if (index == 0 && newOrders > 0)
                              CountBadge(newOrders, color: AppTheme.coralDeep),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (restaurant case final restaurant?)
          InkWell(
            key: const ValueKey('local-side-status'),
            onTap: () => onSelected(2),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFE3E5E8), width: 1.5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    restaurant.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  LocalStatus(restaurant),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// Si el local está abierto, y cuánto tarda.
class LocalStatus extends StatelessWidget {
  const LocalStatus(this.restaurant, {super.key});
  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) => !restaurant.isOpen
      ? const StatusLine(
          color: AppTheme.coralDeep,
          text: 'Cerrado: no te llegan pedidos',
        )
      : StatusLine(
          color: restaurant.isBusy ? AppTheme.brandYellow : AppTheme.success,
          text:
              '${restaurant.isBusy ? 'Muy ocupado' : 'Abierto'} · ${restaurant.preparationTimeLabel}',
        );
}

class StatusLine extends StatelessWidget {
  const StatusLine({required this.color, required this.text, super.key});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 9, color: color),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}

/// El título de cada pantalla en computadora, con sus botones a la derecha.
class LocalHeader extends StatelessWidget {
  const LocalHeader({required this.title, required this.actions, super.key});
  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 26, 32, 22),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 10,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 30,
            letterSpacing: -.7,
            fontWeight: FontWeight.w800,
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: actions,
        ),
      ],
    ),
  );
}

/// Botón redondo de esos títulos: gris, o coral si es la acción principal.
class LocalButton extends StatelessWidget {
  const LocalButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.main = false,
    super.key,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool main;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: const StadiumBorder(),
      backgroundColor: main ? AppTheme.coral : AppTheme.fill,
      foregroundColor: main ? Colors.white : AppTheme.ink,
      textStyle: const TextStyle(
        fontFamily: AppTheme.font,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    ),
    icon: Icon(icon, size: 20),
    label: Text(label),
  );
}
