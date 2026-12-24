import 'dart:js_interop';

import 'package:web/web.dart' as web;

JSFunction? _handler;
bool _warn = false;

void setUnloadWarning(bool warn) {
  if (warn == _warn) return;
  _warn = warn;
  if (warn) {
    _handler = (web.Event event) {
      event.preventDefault();
      (event as web.BeforeUnloadEvent).returnValue = '';
    }.toJS;
    web.window.addEventListener('beforeunload', _handler);
  } else {
    final JSFunction? handler = _handler;
    if (handler != null) {
      web.window.removeEventListener('beforeunload', handler);
    }
    _handler = null;
  }
}
