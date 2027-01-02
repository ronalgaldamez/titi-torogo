import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

class OrderSound {
  OrderSound._() {
    // El navegador calla la pagina hasta que la persona toca algo en ella.
    // No cualquier tecla sirve (Escape no), asi que se le pregunta cada vez.
    final touched = ((web.Event _) {
      blocked.value = !(_touched ?? true);
      untilTouch = false;
      ring(ringing);
    }).toJS;
    web.document.addEventListener('pointerup', touched, true.toJS);
    web.document.addEventListener('keyup', touched, true.toJS);
  }
  static final OrderSound instance = OrderSound._();

  /// Null en navegadores viejos (Firefox 115, Safari 15), que no lo dicen.
  static bool? get _touched => (web.window.navigator as JSObject)
      .getProperty<web.UserActivation?>('userActivation'.toJS)
      ?.hasBeenActive;

  final web.HTMLAudioElement _audio = web.HTMLAudioElement()
    ..src = ui_web.assetManager.getAssetUrl('assets/pedido-nuevo.wav')
    ..preload = 'auto'
    ..loop = true;

  /// El navegador no deja sonar hasta que toquen la pagina.
  final ValueNotifier<bool> blocked = ValueNotifier(!(_touched ?? false));

  @visibleForTesting
  bool ringing = false;

  @visibleForTesting
  bool untilTouch = false;

  /// Suena una y otra vez hasta que se llame con false.
  void ring(bool on) {
    ringing = on;
    if (!ringing && !untilTouch) {
      _audio.pause();
      _audio.currentTime = 0;
    } else if (_audio.paused) {
      _audio.play().toDart.then<void>(
        (_) {},
        onError: (Object error) {
          debugPrint('Sonido: $error');
          // Si se callo a proposito, tambien llega aqui.
          if (ringing || untilTouch) blocked.value = true;
        },
      );
    }
  }

  /// Suena hasta que alguien toque la pagina, aunque la pantalla cambie.
  void ringUntilTouch() {
    untilTouch = true;
    ring(ringing);
  }
}
