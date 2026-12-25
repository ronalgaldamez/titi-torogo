import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Abre el marcador con el número puesto: la llamada la hace la persona.
Future<void> callPhone(BuildContext context, String phone) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (await launchUrl(Uri(scheme: 'tel', path: digits))) {
      return;
    }
  } catch (error) {
    debugPrint('No se pudo abrir el marcador: $error');
  }
  messenger.showSnackBar(
    SnackBar(content: Text('No pudimos abrir el teléfono. Marcá al $phone.')),
  );
}
