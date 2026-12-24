/// Starts Aurora online in a browser. Until the online core is wired in, the
/// sign-in page stands over a placeholder that answers like a stopped
/// service. The page never holds an AI key or readable data.
library;

import 'dart:async';

import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'online/online_ports.dart';
import 'web_app/online_app.dart';

void main() {
  setUrlStrategy(null);
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      overrides: [
        onlineBrowserProvider.overrideWithValue(_PlaceholderBrowser()),
      ],
      child: OnlineApp(openSession: (OnlineBrowser _) => null),
    ),
  );
}

/// Stands in for the real browser side until it exists.
final class _PlaceholderBrowser implements OnlineBrowser {
  OnlineBrowserState _state = const OnlineBrowserState(OnlineGate.signIn);
  final StreamController<OnlineBrowserState> _changes =
      StreamController<OnlineBrowserState>.broadcast();

  @override
  OnlineBrowserState get state => _state;

  @override
  Stream<OnlineBrowserState> watch() async* {
    yield _state;
    yield* _changes.stream;
  }

  Future<Never> _stopped() async =>
      throw const OnlineException(OnlineProblem.service);

  @override
  Future<void> signIn(String email, String password) => _stopped();

  @override
  Future<void> forgotPassword(String email) => _stopped();

  @override
  Future<void> setPassword(String password) => _stopped();

  @override
  Future<void> unlock(String passphrase, {required bool stay}) => _stopped();

  @override
  Future<void> syncNow() => _stopped();

  @override
  Future<void> signOut() => _stopped();

  @override
  void toSignIn() {
    _state = const OnlineBrowserState(OnlineGate.signIn);
    _changes.add(_state);
  }
}
