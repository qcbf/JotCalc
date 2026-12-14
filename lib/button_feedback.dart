import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'button_vibration_stub.dart'
    if (dart.library.js_interop) 'button_vibration_web.dart'
    as web;

enum ButtonVibration {
  none(0, 0),
  standard(38, 200),
  light(20, 128),
  heavy(55, 240);

  const ButtonVibration(this._durationMs, this._amplitude);

  static const _androidChannel = MethodChannel(
    'io.github.qcbf.jotcalc/button_vibration',
  );

  final int _durationMs;
  final int _amplitude;

  static bool get isSupported => kIsWeb
      ? web.isSupported
      : defaultTargetPlatform == TargetPlatform.android;

  void play() {
    if (this == none || !isSupported) return;
    if (kIsWeb) {
      web.vibrate(_durationMs);
    } else {
      _androidChannel.invokeMethod<void>('vibrate', {
        'durationMs': _durationMs,
        'amplitude': _amplitude,
      }).ignore();
    }
  }

  VoidCallback? wrap(VoidCallback? action) {
    if (action == null || this == none || !isSupported) return action;
    return () {
      play();
      action();
    };
  }

  ValueChanged<T> wrapValue<T>(ValueChanged<T> action) => (value) {
    play();
    action(value);
  };
}

class ButtonFeedback extends InheritedWidget {
  const ButtonFeedback({
    super.key,
    required this.vibration,
    required super.child,
  });

  final ButtonVibration vibration;

  static ButtonVibration of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ButtonFeedback>()?.vibration ??
      ButtonVibration.standard;

  @override
  bool updateShouldNotify(ButtonFeedback oldWidget) =>
      oldWidget.vibration != vibration;
}
