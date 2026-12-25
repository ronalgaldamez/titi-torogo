import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda la sesion en el telefono, para no pedir la contrasena cada vez que
/// el usuario abre la app.
///
/// Usa `flutter_secure_storage`: Keystore en Android y Keychain en iOS.
/// Las versiones anteriores la guardaban en `shared_preferences` (texto
/// plano); al leer, esa copia vieja se mueve aqui y se borra, asi nadie
/// tiene que volver a iniciar sesion al actualizar.
class AuthStorage {
  static const String _tokenKey = 'torogo_token';
  static const String _roleKey = 'torogo_role';

  /// Vive en `shared_preferences`, que se borra al desinstalar. El Keychain
  /// de iOS no se borra: si falta esta marca, la app se reinstalo y la
  /// sesion vieja no debe abrirse sola.
  static const String _installedKey = 'torogo_installed';

  static const FlutterSecureStorage _secure = FlutterSecureStorage();

  /// Guarda el token y el perfil JUNTOS.
  ///
  /// El perfil se guarda al lado del token porque al abrir la app hay que
  /// decidir a que pantalla entrar (el catalogo del cliente o el menu del
  /// restaurante) sin esperar a que conteste la API. Asi abrir la app con
  /// sesion guardada es instantaneo y no gasta datos.
  ///
  /// OJO: esto es COMODIDAD, no seguridad. Si el perfil guardado quedara
  /// viejo, el backend igual rechaza lo que no corresponda: cada endpoint
  /// del restaurante verifica el perfil contra la base, no contra lo que
  /// diga el telefono.
  Future<void> saveSession({
    required String token,
    required String role,
  }) async {
    await _prepare();
    await _secure.write(key: _tokenKey, value: token);
    await _secure.write(key: _roleKey, value: role);
  }

  Future<String?> readToken() async {
    await _prepare();
    return _secure.read(key: _tokenKey);
  }

  Future<String?> readRole() async {
    await _prepare();
    return _secure.read(key: _roleKey);
  }

  /// Cierra la sesion en este dispositivo: borra las DOS claves.
  ///
  /// Si quedara el perfil sin el token, la proxima apertura entraria a una
  /// pantalla sin sesion y todo fallaria con 401.
  Future<void> clear() async {
    await _secure.delete(key: _tokenKey);
    await _secure.delete(key: _roleKey);
  }

  /// Borra la sesion de una instalacion anterior (iOS) y mueve la guardada
  /// en texto plano por versiones anteriores de la app.
  Future<void> _prepare() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_installedKey) != true) {
      await _secure.deleteAll();
      await prefs.setBool(_installedKey, true);
    }
    final String? token = prefs.getString(_tokenKey);
    if (token == null) {
      return;
    }
    await _secure.write(key: _tokenKey, value: token);
    final String? role = prefs.getString(_roleKey);
    if (role != null) {
      await _secure.write(key: _roleKey, value: role);
    }
    await prefs.remove(_tokenKey);
    await prefs.remove(_roleKey);
  }
}
