import 'package:flutter/material.dart';

import '../../../core/app_icons.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/restaurant.dart';
import '../../shared/brand_widgets.dart';
import 'restaurant_images_editor.dart';

class RestaurantLocalContent extends StatelessWidget {
  const RestaurantLocalContent({
    required this.restaurant,
    required this.saving,
    required this.onOpen,
    required this.onBusy,
    required this.onPreparation,
    required this.onCategories,
    required this.onHistory,
    required this.onImagesSaved,
    required this.onImagesSaving,
    super.key,
  });

  final Restaurant restaurant;
  final bool saving;
  final ValueChanged<bool> onOpen;
  final ValueChanged<bool> onBusy;
  final VoidCallback onPreparation;
  final VoidCallback onCategories;
  final VoidCallback onHistory;
  final ValueChanged<Restaurant> onImagesSaved;
  final ValueChanged<bool> onImagesSaving;

  @override
  Widget build(BuildContext context) {
    final open = restaurant.isOpen;
    final images = RestaurantImagesEditor(
      // Si cambia el tamaño de la ventana, la foto sin guardar no se pierde.
      key: const GlobalObjectKey('local-images'),
      restaurant: restaurant,
      disabled: saving,
      onSaved: onImagesSaved,
      onSaving: onImagesSaving,
    );
    final panel = BrandPanel(
      children: [
        _Toggle(
          key: const ValueKey('local-open'),
          title: open ? 'Abierto' : 'Cerrado',
          titleSize: 22,
          subtitle: open
              ? 'Recibís pedidos nuevos'
              : 'No aparecés en la app ni te llegan pedidos',
          value: open,
          onChanged: saving ? null : onOpen,
        ),
        const _Line(),
        _Toggle(
          key: const ValueKey('local-busy'),
          title: 'Muy ocupado',
          titleSize: 17,
          subtitle: open
              ? 'Suma 50% al tiempo, hasta 45 min'
              : 'Abrí el local para activarlo',
          value: restaurant.isBusy,
          onChanged: saving || !open ? null : onBusy,
        ),
        const _Line(),
        InkWell(
          key: const ValueKey('edit-preparation'),
          onTap: saving ? null : onPreparation,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Tiempo de preparación', style: brandPanelCaption),
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        restaurant.preparationTimeLabel,
                        key: const ValueKey('local-delivery-time'),
                        style: const TextStyle(
                          fontSize: 32,
                          height: 1.2,
                          letterSpacing: -.8,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.brandYellow,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Cambiar',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const Icon(
                    AppIcons.chevronRight,
                    size: 22,
                    color: Colors.white,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
    final rows = [
      _Row(
        key: const ValueKey('local-categories'),
        icon: AppIcons.food,
        title: 'Tipos de comida',
        subtitle: restaurant.foodCategories.isEmpty
            ? 'Elegilos para que te encuentren'
            : restaurant.foodCategories
                  .map((category) => category.name)
                  .join(', '),
        onTap: saving ? null : onCategories,
      ),
      _Row(
        icon: AppIcons.history,
        // En computadora la lista ya tiene su borde.
        line: !isWide(context),
        title: 'Historial de pedidos',
        subtitle: 'Entregados, rechazados y cancelados',
        onTap: onHistory,
      ),
    ];
    if (isWide(context)) {
      final border = BoxDecoration(
        border: Border.all(color: const Color(0xFFE3E5E8), width: 1.5),
        borderRadius: BorderRadius.circular(24),
      );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 20,
          children: [
            Expanded(
              child: Column(
                spacing: 20,
                children: [
                  Container(
                    clipBehavior: Clip.antiAlias,
                    padding: const EdgeInsets.only(bottom: 18),
                    decoration: border,
                    child: images,
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 6,
                    ),
                    decoration: border,
                    child: Column(children: rows),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [panel, if (saving) const LinearProgressIndicator()],
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        images,
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              panel,
              if (saving) const LinearProgressIndicator(),
              const SizedBox(height: 8),
              ...rows,
            ],
          ),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 14),
    child: Divider(color: Color(0xFF2B4C59)),
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.title,
    required this.titleSize,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    super.key,
  });
  final String title;
  final double titleSize;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: titleSize,
                    letterSpacing: -.3,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(subtitle, style: brandPanelCaption),
              ],
            ),
          ),
          const SizedBox(width: 12),
          BrandSwitch(
            value: value,
            onChanged: onChanged,
            inactiveColor: BrandSwitch.onPanel,
          ),
        ],
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.line = true,
    super.key,
  });
  final bool line;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(vertical: 6),
    shape: line ? const Border(bottom: BorderSide(color: AppTheme.line)) : null,
    leading: Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: AppTheme.fill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon),
    ),
    title: Text(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
    subtitle: Text(
      subtitle,
      style: const TextStyle(fontSize: 14, color: AppTheme.inkMuted),
    ),
    trailing: const Icon(AppIcons.chevronRight, color: AppTheme.inkMuted),
    onTap: onTap,
  );
}
