{{flutter_js}}
{{flutter_build_config}}

// En ToroGo la app vive en /pedir y sus archivos en otra carpeta (ver
// backend/resources/views/landing/order.blade.php). Con «flutter run», no.
_flutter.loader.load({ config: window.torogoConfig ?? {} });
