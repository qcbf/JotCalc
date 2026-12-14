import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart';

bool get isSupported => window.navigator
    .getProperty<JSAny?>('vibrate'.toJS)
    .typeofEquals('function');

void vibrate(int duration) => window.navigator.vibrate(duration.toJS);
