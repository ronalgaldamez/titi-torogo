import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';

/// El correo público de ToroGo, el mismo de la web.
const supportEmail = 'torogoappsv@gmail.com';

/// Una página de información de la web: vive en el mismo servidor que la API.
Uri webInfoPage(String document) => Uri.parse(
  '${ApiClient.baseUrl.replaceFirst(RegExp(r'/api/?$'), '')}/informacion/$document',
);

/// Abre [uri] en la app que corresponda; si no hay ninguna, muestra [failure].
Future<void> openSupportMail(BuildContext context, {int? orderId}) => openLink(
  context,
  Uri(
    scheme: 'mailto',
    path: supportEmail,
    query:
        'subject=${Uri.encodeComponent(orderId == null ? 'Ayuda con ToroGo' : 'Ayuda con el pedido #$orderId')}',
  ),
  failure: 'Escribinos a $supportEmail.',
);

Future<void> openLink(
  BuildContext context,
  Uri uri, {
  required String failure,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (await launchUrl(uri)) {
      return;
    }
  } catch (error) {
    debugPrint('No se pudo abrir ${uri.scheme}: $error');
  }
  messenger.showSnackBar(SnackBar(content: Text(failure)));
}
