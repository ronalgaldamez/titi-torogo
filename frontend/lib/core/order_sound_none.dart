import 'package:flutter/foundation.dart';

class OrderSound {
  OrderSound._();
  static final OrderSound instance = OrderSound._();

  final ValueNotifier<bool> blocked = ValueNotifier(false);

  @visibleForTesting
  bool ringing = false;

  @visibleForTesting
  bool untilTouch = false;

  void ring(bool on) => ringing = on;

  void ringUntilTouch() => untilTouch = true;
}
