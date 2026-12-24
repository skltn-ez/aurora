import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'tab_lock.dart';

const String _lockName = 'aurora-online-engine';

TabLock? createTabLock() {
  try {
    if (!web.window.navigator.has('locks')) return null;
  } catch (_) {
    return null;
  }
  return WebTabLock();
}

final class WebTabLock implements TabLock {
  @override
  Future<TabLease?> tryAcquire({bool steal = false}) {
    final Completer<WebTabLease?> result = Completer<WebTabLease?>();
    WebTabLease? created;
    final JSFunction callback = ((JSAny? lock) {
      if (lock == null || lock.isUndefinedOrNull) {
        if (!result.isCompleted) result.complete(null);
        return Future<void>.value().toJS;
      }
      final WebTabLease lease = WebTabLease();
      created = lease;
      if (!result.isCompleted) result.complete(lease);
      return lease._done.future.toJS;
    }).toJS;
    try {
      web.window.navigator.locks
          .request(
            _lockName,
            web.LockOptions(ifAvailable: !steal, steal: steal),
            callback,
          )
          .toDart
          .then(
            (_) {
              if (!result.isCompleted) result.complete(null);
            },
            onError: (Object _) {
              final WebTabLease? lease = created;
              if (lease != null) lease._lose();
              if (!result.isCompleted) result.complete(null);
            },
          );
    } catch (_) {
      if (!result.isCompleted) result.complete(null);
    }
    return result.future;
  }
}

final class WebTabLease implements TabLease {
  final Completer<void> _done = Completer<void>();
  final StreamController<void> _lost = StreamController<void>.broadcast();
  bool _held = true;

  @override
  Stream<void> get lost => _lost.stream;

  void _lose() {
    if (!_held) return;
    _held = false;
    if (!_lost.isClosed) _lost.add(null);
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> release() async {
    if (!_held) return;
    _held = false;
    if (!_done.isCompleted) _done.complete();
    if (!_lost.isClosed) unawaited(_lost.close());
  }
}
