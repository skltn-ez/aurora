/// One engine per browser profile, across tabs.
///
/// The Web Locks API gives an exclusive lock to the first tab. Other tabs
/// are told it is held, and can take it over when the person chooses them.
library;

import 'dart:async';

import 'tab_lock_stub.dart'
    if (dart.library.js_interop) 'tab_lock_web.dart'
    as impl;

/// The page-wide engine lock.
abstract interface class TabLock {
  /// Waits for the lock. Returns null when another tab holds it and [steal]
  /// is false. With [steal] the other tab loses it and this one gets it.
  Future<TabLease?> tryAcquire({bool steal = false});
}

/// A held lock. [lost] fires if another tab takes it.
abstract interface class TabLease {
  Stream<void> get lost;
  Future<void> release();
}

/// A lock that lets one of this page's tabs run the engine. Null on a
/// platform without Web Locks, where there is nothing to arbitrate.
TabLock? createTabLock() => impl.createTabLock();

/// In memory lock for tests.
final class MemoryTabLock implements TabLock {
  MemoryTabLease? _current;

  @override
  Future<TabLease?> tryAcquire({bool steal = false}) async {
    final MemoryTabLease? held = _current;
    if (held != null) {
      if (!steal) return null;
      held._lose();
    }
    final MemoryTabLease lease = MemoryTabLease(this);
    _current = lease;
    return lease;
  }
}

final class MemoryTabLease implements TabLease {
  MemoryTabLease(this._lock);

  final MemoryTabLock _lock;
  final StreamController<void> _lost = StreamController<void>.broadcast();
  bool _held = true;

  @override
  Stream<void> get lost => _lost.stream;

  void _lose() {
    if (!_held) return;
    _held = false;
    if (!_lost.isClosed) _lost.add(null);
  }

  @override
  Future<void> release() async {
    if (!_held) return;
    _held = false;
    if (identical(_lock._current, this)) _lock._current = null;
    if (!_lost.isClosed) unawaited(_lost.close());
  }
}
