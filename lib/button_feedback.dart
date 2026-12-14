import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'button_vibration_stub.dart'
    if (dart.library.js_interop) 'button_vibration_web.dart'
    as web;

enum ButtonVibration {
  none(0, null),
  standard(20, HapticFeedback.lightImpact),
  light(10, HapticFeedback.selectionClick),
  heavy(35, HapticFeedback.vibrate);

  const ButtonVibration(this._webDuration, this._androidFeedback);

  final int _webDuration;
  final Future<void> Function()? _androidFeedback;

  static bool get isSupported => kIsWeb
      ? web.isSupported
      : defaultTargetPlatform == TargetPlatform.android;

  void play() {
    if (this == none || !isSupported) return;
    if (kIsWeb) {
      web.vibrate(_webDuration);
    } else {
      unawaited(_androidFeedback?.call());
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
