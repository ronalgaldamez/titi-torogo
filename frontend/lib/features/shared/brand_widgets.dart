import 'package:flutter/material.dart';

import '../../core/theme.dart';

const brandPanelCaption = TextStyle(
  fontSize: 14,
  height: 1.4,
  color: Color(0xFFC3D0D5),
);

/// El cuadro marino de lo más importante: disponibilidad, ganancias, PIN.
class BrandPanel extends StatelessWidget {
  const BrandPanel({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: AppTheme.brandNavy,
      borderRadius: BorderRadius.circular(22),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: Colors.white),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// Interruptor verde. [inactiveColor] cambia sobre el cuadro marino.
class BrandSwitch extends StatelessWidget {
  const BrandSwitch({
    required this.value,
    required this.onChanged,
    this.inactiveColor = const Color(0xFF8B929C),
    super.key,
  });

  static const onPanel = Color(0xFF3C5B67);

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color inactiveColor;

  @override
  Widget build(BuildContext context) => Switch(
    value: value,
    onChanged: onChanged,
    activeTrackColor: const Color(0xFF23A25D),
    activeThumbColor: Colors.white,
    inactiveTrackColor: inactiveColor,
    inactiveThumbColor: Colors.white,
    trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
  );
}

/// Filtro en forma de píldora, con un número opcional.
class FilterPill extends StatelessWidget {
  const FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
    this.urgent = false,
    super.key,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final int? count;

  /// El número va en coral: hay algo esperando respuesta.
  final bool urgent;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        backgroundColor: selected ? AppTheme.ink : AppTheme.fill,
        foregroundColor: selected ? Colors.white : AppTheme.ink,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontFamily: AppTheme.font,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: count == null
          ? Text(label)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label),
                const SizedBox(width: 7),
                CountBadge(
                  count!,
                  color: urgent
                      ? AppTheme.coralDeep
                      : selected
                      ? Colors.white
                      : const Color(0xFFE3E5E8),
                  textColor: urgent ? Colors.white : AppTheme.ink,
                ),
              ],
            ),
    ),
  );
}

/// El número redondo de cuántos hay.
class CountBadge extends StatelessWidget {
  const CountBadge(
    this.count, {
    required this.color,
    this.textColor = Colors.white,
    super.key,
  });
  final int count;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 22),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Text(
      '$count',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: textColor,
      ),
    ),
  );
}

/// Aviso centrado: una lista vacía o un error.
class EmptyNotice extends StatelessWidget {
  const EmptyNotice({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    super.key,
  });
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(
            color: AppTheme.fill,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 32),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            height: 1.4,
            color: AppTheme.inkMuted,
          ),
        ),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}

/// Cuántos mensajes sin leer tiene un botón de chat.
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({required this.count, required this.child, super.key});
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    backgroundColor: AppTheme.coral,
    textColor: Colors.white,
    largeSize: 22,
    padding: const EdgeInsets.symmetric(horizontal: 7),
    textStyle: const TextStyle(
      fontFamily: AppTheme.font,
      fontSize: 12,
      fontWeight: FontWeight.w800,
    ),
    label: Text(
      '$count',
      semanticsLabel: count == 1 ? '1 mensaje nuevo' : '$count mensajes nuevos',
    ),
    child: child,
  );
}
