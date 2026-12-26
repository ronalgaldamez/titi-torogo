import 'package:flutter/material.dart';

import 'links.dart';

/// Abre el marcador con el número puesto: la llamada la hace la persona.
Future<void> callPhone(BuildContext context, String phone) => openLink(
  context,
  Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^0-9+]'), '')),
  failure: 'No pudimos abrir el teléfono. Marcá al $phone.',
);
