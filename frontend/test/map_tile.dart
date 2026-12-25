import 'dart:convert';

import 'package:http/http.dart' as http;

/// Un PNG transparente de 1×1: con un 404 el mapa lanza un error en la prueba.
http.Response mapTile() => http.Response.bytes(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  ),
  200,
  headers: {'content-type': 'image/png'},
);
