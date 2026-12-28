import 'package:flutter/material.dart';

import '../../../core/app_icons.dart';
import '../../../core/theme.dart';
import '../../shared/brand_widgets.dart';
import '../courier_presentation.dart';

class CourierHistoryHeader extends StatelessWidget {
  const CourierHistoryHeader({
    required this.period,
    required this.status,
    required this.summary,
    required this.range,
    required this.onPeriod,
    required this.onStatus,
    super.key,
  });
  final String period;
  final String status;
  final Map<String, dynamic>? summary;
  final String? range;
  final ValueChanged<String> onPeriod;
  final ValueChanged<String> onStatus;

  @override
  Widget build(BuildContext context) {
    final deliveries = summary?['deliveries'] as int? ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Tus entregas',
          style: TextStyle(
            fontSize: 28,
            letterSpacing: -.7,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(:key, :value) in const {
              'today': 'Hoy',
              'week': 'Últimos 7 días',
              'month': 'Este mes',
            }.entries)
              FilterPill(
                label: value,
                selected: period == key,
                onTap: () {
                  if (period != key) onPeriod(key);
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (summary != null) ...[
          BrandPanel(
            children: [
              if (range != null) Text(range!, style: brandPanelCaption),
              CourierAmount(summary!['earnings'].toString()),
              const SizedBox(height: 4),
              Text(
                deliveries == 1
                    ? '1 entrega completada'
                    : '$deliveries entregas completadas',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Entregas y propinas, no el efectivo cobrado.',
                style: brandPanelCaption,
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        Row(
          children: [
            const Expanded(
              child: Text(
                'Pedidos',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
            ),
            DropdownButton<String>(
              value: status,
              underline: const SizedBox.shrink(),
              dropdownColor: Colors.white,
              borderRadius: BorderRadius.circular(14),
              icon: const Icon(AppIcons.chevronDown),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('Todos')),
                DropdownMenuItem(value: 'delivered', child: Text('Entregados')),
                DropdownMenuItem(value: 'cancelled', child: Text('Cancelados')),
              ],
              onChanged: (value) {
                if (value != null && value != status) onStatus(value);
              },
            ),
          ],
        ),
      ],
    );
  }
}
