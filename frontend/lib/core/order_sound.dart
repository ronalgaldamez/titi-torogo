/// El sonido de «pedido nuevo» en el navegador. En el telefono suena la
/// notificacion (ver notifications.dart) y esto no hace nada.
library;

export 'order_sound_none.dart'
    if (dart.library.js_interop) 'order_sound_web.dart';
