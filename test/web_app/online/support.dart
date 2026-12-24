/// Fakes for the Aurora online screens.
library;

import 'dart:async';

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/web_app/browser_history_stub.dart';
import 'package:aurora/web_app/online_app.dart';
import 'package:aurora/web_app/online_assistant.dart';
import 'package:aurora/web_app/session.dart';
import 'package:aurora/web_app/web_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support.dart' as web;

class FakeOnlineBrowser implements OnlineBrowser {
  FakeOnlineBrowser([OnlineBrowserState? state])
    : _state = state ?? const OnlineBrowserState(OnlineGate.signIn);

  OnlineBrowserState _state;
  final StreamController<OnlineBrowserState> _changes =
      StreamController<OnlineBrowserState>.broadcast();

  final List<({String email, String password})> signIns = [];
  final List<String> forgot = [];
  final List<String> passwords = [];
  final List<({String passphrase, bool stay})> unlocks = [];
  final List<OnlineGate> toSignInFrom = [];
  int syncs = 0;
  int signOuts = 0;

  /// When set, the next call throws this problem.
  final Map<String, OnlineProblem> problems = <String, OnlineProblem>{};

  /// What a successful sign-in moves to.
  OnlineGate afterSignIn = OnlineGate.passphrase;

  /// What a successful unlock moves to.
  OnlineBrowserState afterUnlock = const OnlineBrowserState(
    OnlineGate.open,
    sync: OnlineState(stage: OnlineStage.synced),
  );

  @override
  OnlineBrowserState get state => _state;

  @override
  Stream<OnlineBrowserState> watch() async* {
    yield _state;
    yield* _changes.stream;
  }

  void emit(OnlineBrowserState next) {
    _state = next;
    _changes.add(next);
  }

  Never _problem(String key) {
    throw OnlineException(problems[key] ?? OnlineProblem.service);
  }

  @override
  Future<void> signIn(String email, String password) async {
    signIns.add((email: email, password: password));
    if (problems.containsKey('signIn')) _problem('signIn');
    emit(OnlineBrowserState(afterSignIn));
  }

  @override
  Future<void> forgotPassword(String email) async {
    forgot.add(email);
    if (problems.containsKey('forgot')) _problem('forgot');
  }

  @override
  Future<void> setPassword(String password) async {
    passwords.add(password);
    if (problems.containsKey('setPassword')) _problem('setPassword');
    emit(const OnlineBrowserState(OnlineGate.passphrase));
  }

  @override
  Future<void> unlock(String passphrase, {required bool stay}) async {
    unlocks.add((passphrase: passphrase, stay: stay));
    if (problems.containsKey('unlock')) _problem('unlock');
    emit(afterUnlock);
  }

  @override
  Future<void> syncNow() async {
    syncs++;
    if (problems.containsKey('sync')) _problem('sync');
    final OnlineState sync = _state.sync;
    emit(
      OnlineBrowserState(
        _state.gate,
        progress: _state.progress,
        sync: OnlineState(
          stage: OnlineStage.synced,
          waiting: 0,
          lastSynced: sync.lastSynced,
        ),
      ),
    );
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    emit(const OnlineBrowserState(OnlineGate.signIn));
  }

  @override
  void toSignIn() {
    toSignInFrom.add(_state.gate);
    emit(const OnlineBrowserState(OnlineGate.signIn));
  }

  Future<void> close() => _changes.close();
}

/// A session whose assistant is the real built-in one used by Aurora online.
final class RealOnlineSession implements BrowserSession {
  RealOnlineSession({AppClock? clock, AuroraDatabase? db})
    : db = db ?? AuroraDatabase.memory(),
      clock =
          clock ?? AppClock(clock: () => DateTime.utc(2026, 12, 24, 11, 42)) {
    assistant = createOnlineAssistant(this.db, this.clock);
  }

  @override
  final AuroraDatabase db;

  @override
  final AppClock clock;

  @override
  late final Assistant assistant;

  bool closed = false;

  @override
  Stream<List<SessionCalendar>> get calendars =>
      const Stream<List<SessionCalendar>>.empty();

  @override
  Future<void> close() async {
    closed = true;
    final Assistant a = assistant;
    if (a is OnlineAssistant) await a.dispose();
    await db.close();
  }
}

final class TestSimplePrefs implements WebSimplePrefs {
  bool _hidden = false;

  @override
  bool get simpleHidden => _hidden;

  @override
  void hideSimple() => _hidden = true;
}

TestSimplePrefs newPrefs() => TestSimplePrefs();

Future<void> pumpOnline(
  WidgetTester tester, {
  required FakeOnlineBrowser browser,
  required BrowserSession session,
  MemoryBrowserHistory? history,
  TestSimplePrefs? prefs,
  Size size = const Size(1280, 800),
  double textScale = 1.0,
  Brightness brightness = Brightness.light,
}) async {
  web.useDesktop(
    tester,
    size: size,
    textScale: textScale,
    brightness: brightness,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [onlineBrowserProvider.overrideWithValue(browser)],
      child: OnlineApp(
        openSession: (OnlineBrowser _) => session,
        history: history ?? MemoryBrowserHistory(),
        simplePrefs: prefs ?? newPrefs(),
      ),
    ),
  );
  await web.flush(tester);
  addTearDown(() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await session.close().timeout(const Duration(seconds: 2), onTimeout: () {});
  });
}
