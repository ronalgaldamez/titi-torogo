import 'package:flutter/foundation.dart' show kIsWeb;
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
Future<void> openSupportMail(
  BuildContext context, {
  int? orderId,
  String? subject,
}) {
  const address = 'Escribinos a $supportEmail.';
  // En una computadora sin programa de correo el navegador igual dice que
  // abrió: ahí la dirección se muestra siempre.
  if (kIsWeb) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: SelectableText(address),
          duration: Duration(seconds: 10),
        ),
      );
  }
  return openLink(
    context,
    Uri(
      scheme: 'mailto',
      path: supportEmail,
      query:
          'subject=${Uri.encodeComponent(subject ?? (orderId == null ? 'Ayuda con ToroGo' : 'Ayuda con el pedido #$orderId'))}',
    ),
    failure: address,
  );
}

Future<void> openInfoPage(BuildContext context, String document) => openLink(
  context,
  webInfoPage(document),
  failure: 'No pudimos abrir la página. Probá de nuevo.',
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
