import 'dart:async';

import 'package:aurora/online/browser/online_browser_extra.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/web_app/online_app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart' as web;

final class TabsBrowser implements OnlineBrowser, OnlineTabsBrowser {
  TabsBrowser(this._state);

  OnlineBrowserState _state;
  final StreamController<OnlineBrowserState> _changes =
      StreamController<OnlineBrowserState>.broadcast();
  final StreamController<void> _tabChanges = StreamController<void>.broadcast();
  bool held = true;
  int used = 0;

  @override
  OnlineBrowserState get state => _state;

  @override
  Stream<OnlineBrowserState> watch() async* {
    yield _state;
    yield* _changes.stream;
  }

  @override
  bool get heldByAnotherTab => held;

  @override
  Stream<void> get tabChanges => _tabChanges.stream;

  @override
  Future<void> useHere() async {
    used++;
    held = false;
    _tabChanges.add(null);
  }

  @override
  Future<void> signIn(String email, String password) async {}
  @override
  Future<void> forgotPassword(String email) async {}
  @override
  Future<void> setPassword(String password) async {}
  @override
  Future<void> unlock(String passphrase, {required bool stay}) async {}
  @override
  Future<void> syncNow() async {}
  @override
  Future<void> signOut() async {}
  @override
  void toSignIn() {
    _state = const OnlineBrowserState(OnlineGate.signIn);
    _changes.add(_state);
  }

  Future<void> close() async {
    await _changes.close();
    await _tabChanges.close();
  }
}

void main() {
  testWidgets('another tab shows the sentence and can take over', (
    WidgetTester tester,
  ) async {
    web.useDesktop(tester);
    final TabsBrowser browser = TabsBrowser(
      const OnlineBrowserState(OnlineGate.signIn),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [onlineBrowserProvider.overrideWithValue(browser)],
        child: OnlineApp(openSession: (_) => null),
      ),
    );
    await web.flush(tester);
    expect(find.text('Aurora is already open in another tab.'), findsOneWidget);
    await tester.tap(find.text('Use it here'));
    await tester.pump();
    expect(browser.used, 1);
    await browser.close();
  });

  testWidgets('a build with no online service shows the service message', (
    WidgetTester tester,
  ) async {
    web.useDesktop(tester);
    await tester.pumpWidget(
      ProviderScope(child: OnlineApp(openSession: (_) => null)),
    );
    await web.flush(tester);
    expect(
      find.text("The online service didn't answer. Try again in a moment."),
      findsOneWidget,
    );
    expect(find.text('Welcome back'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
