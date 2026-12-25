import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/user.dart';
import '../shared/client_profile_widgets.dart';

/// Los datos del motorista, solo de consulta: los cambia el administrador.
class CourierPersonalInfoSheet extends StatelessWidget {
  const CourierPersonalInfoSheet({required this.user, super.key});
  final User user;

  @override
  Widget build(BuildContext context) => ProfileSheet(
    title: 'Datos personales',
    onClose: () => Navigator.pop(context),
    children: [
      for (final entry in {
        'Nombre': user.name,
        'Teléfono': ?user.phone,
        'Correo electrónico': user.email,
      }.entries) ...[
        Text(
          entry.key,
          style: const TextStyle(fontSize: 14, color: AppTheme.inkMuted),
        ),
        const SizedBox(height: 3),
        SelectableText(
          entry.value,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const Divider(height: 28),
      ],
      const Text(
        'Si necesitás corregir tus datos, contactá al administrador.',
        style: TextStyle(fontSize: 14, height: 1.4, color: AppTheme.inkMuted),
      ),
      const SizedBox(height: 24),
      ProfilePrimaryButton(
        label: 'Volver al perfil',
        onPressed: () => Navigator.pop(context),
      ),
    ],
  );
}
