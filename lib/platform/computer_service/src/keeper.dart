/// [ComputerServiceKeeper] starts, updates and stops `ComputerLinkService` in
/// step with a [ComputerLink]. The service keeps the phone's network alive
/// while Aurora is in the background; it holds the phone awake only while a
/// computer has Aurora open.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart';

import '../../../link/link_ports.dart';

/// The platform channel to Android's `ComputerChannel`.
const MethodChannel kComputerServiceChannel = MethodChannel(
  'com.skltn.aurora/computer_service',
);

/// True after Android refused to start the foreground service. The pane
/// shows its "That didn't work" line until the user tries again.
final ValueNotifier<bool> computerServiceFailed = ValueNotifier<bool>(false);

/// Watches a [ComputerLink] and drives Android's foreground service. A
/// failed start turns the link off instead of crashing; a "Turn off" from the
/// service's notification turns the link off here.
class ComputerServiceKeeper {
  ComputerServiceKeeper({required this.link, MethodChannel? channel})
    : _channel = channel ?? kComputerServiceChannel {
    _channel.setMethodCallHandler(_onPlatformCall);
  }

  final ComputerLink link;
  final MethodChannel _channel;

  StreamSubscription<ComputerLinkState>? _sub;
  Future<void> _tail = Future<void>.value();
  bool _running = false;
  _Notice? _shown;
  bool _disposed = false;

  /// Starts watching the link. Safe to call more than once.
  void start() {
    if (_sub != null || _disposed) return;
    _sub = link.watch().listen(_onState, onError: (Object _) {});
    _onState(link.state);
  }

  void _onState(ComputerLinkState state) {
    if (_disposed) return;
    final Future<void> run = _tail.then((_) => _sync(state));
    _tail = run.then((_) {}, onError: (Object _) {});
  }

  Future<void> _sync(ComputerLinkState state) async {
    if (_disposed) return;
    // Also without Wi-Fi: Android would refuse a start later, in the
    // background, when the address comes back.
    if (state.on && !state.starting) {
      final LinkedComputer? open = _firstOpen(state.computers);
      final _Notice notice = _Notice(
        address: state.address,
        open: open != null,
        computer: open?.name,
      );
      if (!_running) {
        computerServiceFailed.value = false;
        try {
          await _channel.invokeMethod<void>('start', notice.toMap());
          _running = true;
          _shown = notice;
        } catch (_) {
          _running = false;
          _shown = null;
          computerServiceFailed.value = true;
          await _turnOffLink();
        }
      } else if (notice != _shown) {
        try {
          await _channel.invokeMethod<void>('update', notice.toMap());
          _shown = notice;
        } catch (_) {
          // The next change to the link tries again.
        }
      }
    } else if (_running) {
      _running = false;
      _shown = null;
      try {
        await _channel.invokeMethod<void>('stop');
      } catch (_) {
        // It is already gone, or the phone will stop it with the task.
      }
    }
  }

  Future<void> _turnOffLink() async {
    try {
      await link.turnOff();
    } catch (_) {
      // Nothing more can be done from here.
    }
  }

  Future<Object?> _onPlatformCall(MethodCall call) async {
    if (call.method == 'turnOff') {
      _running = false;
      _shown = null;
      await _turnOffLink();
    }
    return null;
  }

  /// Stops watching after the service has caught up with the link, so a link
  /// that was just turned off leaves no notification behind.
  Future<void> close() async {
    if (_disposed) return;
    _onState(link.state);
    await _tail;
    dispose();
  }

  /// Stops watching. The service itself ends with the app task.
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _sub = null;
    _channel.setMethodCallHandler(null);
  }
}

LinkedComputer? _firstOpen(List<LinkedComputer> computers) {
  for (final LinkedComputer computer in computers) {
    if (computer.open) return computer;
  }
  return null;
}

final class _Notice {
  const _Notice({this.address, required this.open, this.computer});

  final String? address;
  final bool open;
  final String? computer;

  Map<String, Object?> toMap() => <String, Object?>{
    'address': address,
    'open': open,
    'computer': computer,
  };

  @override
  bool operator ==(Object other) =>
      other is _Notice &&
      other.address == address &&
      other.open == open &&
      other.computer == computer;

  @override
  int get hashCode => Object.hash(address, open, computer);
}
