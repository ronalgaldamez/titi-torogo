import 'package:flutter/material.dart';

import '../app_icons.dart';
import '../theme.dart';
import 'torogo_wordmark.dart';

/// Desde este ancho la pantalla se arma para computadora.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 1000;

/// El margen que centra el contenido y lo deja, como mucho, de [max] de ancho.
EdgeInsets pageSides(BuildContext context, {double max = 1312}) {
  final free = (MediaQuery.sizeOf(context).width - max) / 2;
  return EdgeInsets.symmetric(horizontal: free < 32 ? 32 : free);
}

/// Formularios y listas de una sola columna: angostos en computadora.
const double _formWidth = 720;

EdgeInsets formSides(BuildContext context) => isWide(context)
    ? pageSides(context, max: _formWidth)
    : const EdgeInsets.symmetric(horizontal: 16);

/// La barra de esas pantallas. El logo vuelve atrás, igual que la flecha: así
/// respeta las que no dejan salir mientras guardan.
PreferredSizeWidget formBar(
  BuildContext context, {
  List<Widget> actions = const [],
}) => isWide(context)
    ? WebBar(
        max: _formWidth,
        onHome: () => Navigator.of(context).maybePop(),
        actions: actions,
      )
    : AppBar(actions: actions);

/// La barra de arriba en computadora: logo, algo al centro y acciones.
class WebBar extends StatelessWidget implements PreferredSizeWidget {
  const WebBar({
    this.middle,
    this.actions = const [],
    this.onHome,
    this.max = 1312,
    super.key,
  });

  final Widget? middle;
  final List<Widget> actions;

  /// Al tocar el logo. Sin esto, vuelve al Inicio cerrando lo de encima.
  final VoidCallback? onHome;
  final double max;

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    child: Container(
      height: preferredSize.height,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.line)),
      ),
      padding: pageSides(context, max: max),
      child: Row(
        spacing: 16,
        children: [
          if (Navigator.of(context).canPop())
            IconButton(
              tooltip: 'Volver',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(AppIcons.back),
            ),
          Tooltip(
            message: 'Ir al inicio',
            child: InkWell(
              onTap:
                  onHome ??
                  () => Navigator.of(context).popUntil((r) => r.isFirst),
              borderRadius: BorderRadius.circular(8),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: ToroGoWordmark(),
              ),
            ),
          ),
          Expanded(child: middle ?? const SizedBox.shrink()),
          ...actions,
        ],
      ),
    ),
  );
}

/// Tarjeta blanca con borde, para las columnas de computadora.
class WebCard extends StatelessWidget {
  const WebCard({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppTheme.line),
      borderRadius: BorderRadius.circular(24),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 24,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: child,
  );
}
