import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/platform/computer_service/computer_service.dart';
import 'package:aurora/platform/reminders/reminders.dart'
    show NotificationAccess;
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/settings/settings_providers.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

final class _FakeLink implements ComputerLink {
  _FakeLink([ComputerLinkState initial = const ComputerLinkState()])
    : _state = initial;

  ComputerLinkState _state;
  final StreamController<ComputerLinkState> _controller =
      StreamController<ComputerLinkState>.broadcast();
  int turnOns = 0;
  int turnOffs = 0;
  final List<String> removed = <String>[];

  @override
  ComputerLinkState get state => _state;

  @override
  Stream<ComputerLinkState> watch() async* {
    yield _state;
    yield* _controller.stream;
  }

  void emit(ComputerLinkState next) {
    _state = next;
    _controller.add(next);
  }

  @override
  Future<void> turnOn() async {
    turnOns++;
    emit(const ComputerLinkState(on: true, starting: true));
  }

  @override
  Future<void> turnOff() async {
    turnOffs++;
    if (_state.on || _state.starting) emit(const ComputerLinkState());
  }

  @override
  Future<void> remove(String computerId) async => removed.add(computerId);

  Future<void> close() => _controller.close();
}

class _Reminders extends UnavailableRemindersPort {
  _Reminders(this.access);

  NotificationAccess access;
  int requests = 0;

  @override
  Future<NotificationAccess> notificationAccess() async => access;

  @override
  Future<NotificationAccess> requestNotifications() async {
    requests++;
    return access;
  }
}

const LinkedComputer _chrome = LinkedComputer(
  id: 'c1',
  name: 'Chrome on Windows',
  open: true,
);

const LinkedComputer _chromeClosed = LinkedComputer(
  id: 'c1',
  name: 'Chrome on Windows',
  open: false,
);

const Key _codeKey = ValueKey<String>('computer-code');

const ComputerLinkState _waiting = ComputerLinkState(
  on: true,
  address: '192.168.1.24:4747',
  code: '482913',
);

Widget _app(
  Env env, {
  _FakeLink? link,
  Brightness brightness = Brightness.light,
  double textScale = 1,
  NotificationAccess access = NotificationAccess.granted,
  _Reminders? reminders,
  bool root = false,
}) {
  final _Reminders port = reminders ?? _Reminders(access);
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      computerLinkProvider.overrideWithValue(link),
      remindersPortProvider.overrideWithValue(port),
      notificationAccessProvider.overrideWith((ref) async => port.access),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(body: SettingsPage(initialPane: root ? null : 'web')),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Env env, {
  _FakeLink? link,
  Brightness brightness = Brightness.light,
  double textScale = 1,
  Size size = const Size(390, 1400),
  NotificationAccess access = NotificationAccess.granted,
  _Reminders? reminders,
  bool root = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      env,
      link: link,
      brightness: brightness,
      textScale: textScale,
      access: access,
      reminders: reminders,
      root: root,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _toastGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

Finder _pressable(String label) => find.byWidgetPredicate(
  (Widget w) => w is AuroraPressable && w.semanticLabel == label,
);

void main() {
  late Env env;
  late _FakeLink link;

  setUp(() {
    env = Env();
    link = _FakeLink();
  });

  tearDown(() async {
    computerServiceFailed.value = false;
    await link.close();
    await env.close();
  });

  final List<(String, ComputerLinkState, String, NotificationAccess)> cases =
      <(String, ComputerLinkState, String, NotificationAccess)>[
        (
          'off',
          const ComputerLinkState(),
          'Open Aurora in a browser on the same Wi-Fi. Changes on either one '
              'show up on both.',
          NotificationAccess.granted,
        ),
        (
          'starting',
          const ComputerLinkState(on: true, starting: true),
          'Getting ready',
          NotificationAccess.granted,
        ),
        ('waiting', _waiting, '192.168.1.24:4747', NotificationAccess.granted),
        (
          'connected',
          const ComputerLinkState(
            on: true,
            address: '192.168.1.24:4747',
            code: '482913',
            computers: <LinkedComputer>[_chrome],
          ),
          'Open now',
          NotificationAccess.granted,
        ),
        (
          'not open',
          const ComputerLinkState(
            on: true,
            address: '192.168.1.24:4747',
            code: '482913',
            computers: <LinkedComputer>[_chromeClosed],
          ),
          'Not open right now',
          NotificationAccess.granted,
        ),
        (
          'no Wi-Fi',
          const ComputerLinkState(on: true, problem: LinkProblem.noWifi),
          'Connect this phone to Wi-Fi first.',
          NotificationAccess.granted,
        ),
        (
          'port taken',
          const ComputerLinkState(problem: LinkProblem.portTaken),
          "That didn't work. Turn it off and on again.",
          NotificationAccess.granted,
        ),
        (
          'failed',
          const ComputerLinkState(problem: LinkProblem.failed),
          "That didn't work. Turn it off and on again.",
          NotificationAccess.granted,
        ),
        (
          'notifications off',
          _waiting,
          "Notifications are off, so you won't see that it's on.",
          NotificationAccess.denied,
        ),
      ];

  for (final Brightness brightness in Brightness.values) {
    for (final (
          String name,
          ComputerLinkState state,
          String expected,
          NotificationAccess access,
        )
        in cases) {
      testWidgets('$name fits at 320 px and 200% text in ${brightness.name}', (
        WidgetTester tester,
      ) async {
        link.emit(state);
        await _pump(
          tester,
          env,
          link: link,
          brightness: brightness,
          textScale: 2,
          size: const Size(320, 3000),
          access: access,
        );
        expect(find.text(expected), findsWidgets, reason: name);
        expect(tester.takeException(), isNull, reason: name);
      });
    }
  }

  testWidgets('a service start failure shows the problem line', (tester) async {
    computerServiceFailed.value = true;
    await _pump(tester, env, link: link);
    expect(
      find.text("That didn't work. Turn it off and on again."),
      findsOneWidget,
    );
    computerServiceFailed.value = false;
  });

  testWidgets('a missing link hides the row in Settings', (tester) async {
    await _pump(tester, env, root: true);
    expect(find.text('Use on your computer'), findsNothing);
    expect(find.text('Phone'), findsOneWidget);
  });

  testWidgets('the row subtitle follows the link state', (tester) async {
    await _pump(tester, env, link: link, root: true);
    expect(find.text('Use on your computer'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);

    link.emit(const ComputerLinkState(on: true, starting: true));
    await tester.pumpAndSettle();
    expect(find.text('On, waiting for a computer'), findsOneWidget);

    link.emit(
      const ComputerLinkState(
        on: true,
        address: '192.168.1.24:4747',
        code: '482913',
        computers: <LinkedComputer>[_chrome],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chrome on Windows connected'), findsOneWidget);
  });

  testWidgets('the switch asks for notifications and starts the link', (
    tester,
  ) async {
    final _Reminders reminders = _Reminders(NotificationAccess.denied);
    await _pump(tester, env, link: link, reminders: reminders);
    await tester.tap(_pressable('Use on your computer'));
    await tester.pumpAndSettle();
    expect(link.turnOns, 1);
    expect(reminders.requests, 1);
    expect(find.textContaining('Notifications are off'), findsOneWidget);
  });

  testWidgets('turning off stops the link', (tester) async {
    link.emit(_waiting);
    await _pump(tester, env, link: link);
    await tester.tap(_pressable('Use on your computer'));
    await tester.pumpAndSettle();
    expect(link.turnOffs, 1);
    expect(find.text('Turn off by itself'), findsNothing);
  });

  testWidgets('the waiting pane shows the address and code by the digit', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    link.emit(_waiting);
    await _pump(tester, env, link: link);

    expect(find.text('192.168.1.24:4747'), findsOneWidget);
    expect(find.text('482 913'), findsOneWidget);
    expect(find.bySemanticsLabel('Code, 4 8 2 9 1 3'), findsOneWidget);
    expect(find.text("Open this in your computer's browser"), findsOneWidget);
    expect(find.text('Type this code there'), findsOneWidget);
    expect(
      find.text('A new code comes every 5 minutes, and after each use.'),
      findsOneWidget,
    );
    expect(find.text('On your Wi-Fi'), findsOneWidget);
    expect(find.text('Turn off by itself'), findsOneWidget);
    expect(
      find.text('After an hour with no computer connected'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Your computer talks straight to this phone, with no cloud in '
        'between. It never sees your AI keys. Use it only on Wi-Fi you trust.',
      ),
      findsOneWidget,
    );

    final Size before = tester.getSize(find.byKey(_codeKey));
    link.emit(
      const ComputerLinkState(
        on: true,
        address: '192.168.1.24:4747',
        code: '913482',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('913 482'), findsOneWidget);
    expect(tester.getSize(find.byKey(_codeKey)), before);
    semantics.dispose();
  });

  testWidgets('Turn off by itself saves the setting', (tester) async {
    link.emit(_waiting);
    await _pump(tester, env, link: link);
    expect(await env.settings.getBool(SettingKeys.computerLinkIdleOff), isTrue);

    await tester.tap(find.bySemanticsLabel('Turn off by itself'));
    await tester.pumpAndSettle();
    expect(
      await env.settings.getBool(SettingKeys.computerLinkIdleOff),
      isFalse,
    );
  });

  testWidgets('a connected computer can be removed and another added', (
    tester,
  ) async {
    final List<String> copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add(
            (call.arguments as Map<Object?, Object?>)['text']! as String,
          );
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    link.emit(
      const ComputerLinkState(
        on: true,
        address: '192.168.1.24:4747',
        code: '482913',
        computers: <LinkedComputer>[_chrome],
      ),
    );
    await _pump(tester, env, link: link);

    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Chrome on Windows'), findsOneWidget);
    expect(find.text('Open now'), findsOneWidget);
    expect(find.text('192.168.1.24:4747'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Add another computer'));
    await tester.pumpAndSettle();
    expect(find.text('192.168.1.24:4747'), findsOneWidget);
    expect(find.text('482 913'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Copy address'));
    await tester.pumpAndSettle();
    expect(copied, <String>['192.168.1.24:4747']);
    expect(find.text('Address copied'), findsOneWidget);
    await _toastGone(tester);

    await tester.tap(find.bySemanticsLabel('Remove Chrome on Windows'));
    await tester.pumpAndSettle();
    expect(link.removed, <String>['c1']);
    expect(find.text('Chrome on Windows removed'), findsOneWidget);
    await _toastGone(tester);
  });

  testWidgets('controls are labelled and at least 48 px tall', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    link.emit(_waiting);
    await _pump(tester, env, link: link);

    Finder pressable(String label) => find.byWidgetPredicate(
      (Widget w) => w is AuroraPressable && w.semanticLabel == label,
    );

    for (final String label in <String>[
      'Use on your computer',
      'Turn off by itself',
      'Copy address',
    ]) {
      expect(find.bySemanticsLabel(label), findsWidgets, reason: label);
      final Size size = tester.getSize(pressable(label));
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
      expect(size.width, greaterThanOrEqualTo(48), reason: label);
    }

    link.emit(
      const ComputerLinkState(
        on: true,
        address: '192.168.1.24:4747',
        code: '482913',
        computers: <LinkedComputer>[_chromeClosed],
      ),
    );
    await tester.pumpAndSettle();
    for (final String label in <String>[
      'Add another computer',
      'Remove Chrome on Windows',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      final Size size = tester.getSize(pressable(label));
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
      expect(size.width, greaterThanOrEqualTo(48), reason: label);
    }
    semantics.dispose();
  });
}
