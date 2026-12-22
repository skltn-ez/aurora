/// The Updates pane's port over [UpdateController]. The controller is made
/// after the first frame, so the port says "not available" until it is
/// attached.
library;

import 'dart:async';

import 'package:aurora/platform/updates/updates.dart';
import 'package:aurora/ui/settings/settings_services.dart';

/// [UpdatesPort] backed by the real update controller.
final class AuroraUpdatesPort implements UpdatesPort {
  UpdateController? _controller;
  StreamController<UpdateState>? _states;
  void Function()? _onChange;

  /// Set by [dismiss]: show the idle card until the controller changes.
  bool _dismissed = false;

  /// Connects the real controller. Calling it again replaces the old one.
  void attach(UpdateController controller) {
    detach();
    final StreamController<UpdateState> states =
        StreamController<UpdateState>.broadcast();
    void onChange() {
      _dismissed = false;
      if (!states.isClosed) states.add(controller.state);
    }

    controller.addListener(onChange);
    _controller = controller;
    _states = states;
    _onChange = onChange;
  }

  /// Detaches and stops listening. Safe to call more than once.
  void detach() {
    final UpdateController? c = _controller;
    final void Function()? listener = _onChange;
    if (c != null && listener != null) c.removeListener(listener);
    _states?.close();
    _states = null;
    _controller = null;
    _onChange = null;
  }

  @override
  bool get isAvailable => _controller != null;

  UpdateState _shown(UpdateState s) =>
      _dismissed ? UpdateIdle(currentVersion: currentVersion) : s;

  @override
  Stream<UpdateState> watchState() async* {
    final UpdateController? c = _controller;
    final StreamController<UpdateState>? states = _states;
    if (c == null || states == null) {
      yield UpdateIdle(currentVersion: currentVersion);
      return;
    }
    yield _shown(c.state);
    yield* states.stream.map(_shown);
  }

  @override
  String get currentVersion => _controller?.currentVersion ?? '—';

  @override
  DateTime? get lastCheckedAt => _controller?.lastCheckedAt;

  @override
  Future<void> checkForUpdates() async => _controller?.checkForUpdates();

  @override
  Future<void> download() async => _controller?.download();

  @override
  void cancel() => _controller?.cancelDownload();

  @override
  Future<void> install() async => _controller?.install();

  @override
  Future<void> openInstallSettings() async =>
      _controller?.openInstallSettings();

  @override
  Future<void> retry() async => _controller?.retry();

  @override
  void dismiss() {
    _dismissed = true;
    final StreamController<UpdateState>? states = _states;
    if (states != null && !states.isClosed) {
      states.add(UpdateIdle(currentVersion: currentVersion));
    }
  }
}
