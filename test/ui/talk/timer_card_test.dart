import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart'
    show NotificationAccess;
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/talk/talk_cards.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

final class _DeniedReminders implements RemindersPort {
  @override
  Future<NotificationAccess> notificationAccess() async =>
      NotificationAccess.denied;

  @override
  Future<NotificationAccess> requestNotifications() async =>
      NotificationAccess.denied;

  @override
  Future<bool?> exactAlarmsAllowed() async => true;

  @override
  Future<bool?> requestExactAlarms() async => true;

  @override
  Future<bool> testReminder() async => false;

  @override
  Future<bool> openSettings() async => false;
}

CardEntry _card(String id, {String label = 'Timer started'}) => CardEntry(
  id: 'c1',
  kind: CardKind.change,
  state: CardState.added,
  label: label,
  title: 'Tea',
  targetId: id,
  canUndo: true,
  isTimer: true,
);

Widget _app(
  Env env,
  CardEntry entry, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  RemindersPort? port,
  Size size = const Size(390, 844),
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      if (port != null) remindersPortProvider.overrideWithValue(port),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(scale), size: size),
          child: child!,
        );
      },
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[TalkTimerCard(entry: entry)],
        ),
      ),
    ),
  );
}

Future<void> _flush(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 30)),
  );
  await tester.pump();
}

void main() {
  late Env env;
  late TimerRepository timers;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    timers = TimerRepository(env.db, env.ctx);
  });
  tearDown(() => env.close());

  testWidgets('ticks once a second and pauses and resumes', (
    WidgetTester tester,
  ) async {
    final CountdownTimer timer = await timers.start(
      length: const Duration(minutes: 5),
      name: 'Tea',
    );
    await tester.pumpWidget(_app(env, _card(timer.id)));
    await tester.pump();

    expect(find.text('Tea'), findsWidgets);
    expect(find.text('5:00'), findsOneWidget);
    expect(find.text('Ends at 9:05 am'), findsOneWidget);

    env.clock.advance(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('4:59'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await _flush(tester);
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);

    env.clock.advance(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('4:59'), findsOneWidget);

    await tester.tap(find.text('+1 min'));
    await _flush(tester);
    expect(find.text('5:59'), findsOneWidget);

    await tester.tap(find.text('Resume'));
    await _flush(tester);
    expect(find.text('Pause'), findsOneWidget);
  });

  testWidgets('cancel shows Cancelled and takes the buttons away', (
    WidgetTester tester,
  ) async {
    final CountdownTimer timer = await timers.start(
      length: const Duration(minutes: 5),
      name: 'Tea',
    );
    await tester.pumpWidget(_app(env, _card(timer.id)));
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await _flush(tester);

    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(find.text('+1 min'), findsNothing);
  });

  testWidgets('a finished timer shows when it ended and can add a minute', (
    WidgetTester tester,
  ) async {
    final CountdownTimer timer = await timers.start(
      length: const Duration(minutes: 5),
      name: 'Tea',
    );
    env.clock.advance(const Duration(minutes: 5, seconds: 1));
    await tester.pumpWidget(_app(env, _card(timer.id)));
    await tester.pump();

    expect(find.text('Finished at 9:05 am'), findsOneWidget);
    expect(find.text('+1 min'), findsOneWidget);

    await tester.tap(find.text('+1 min'));
    await _flush(tester);
    final CountdownTimer again = (await timers.byId(timer.id))!;
    expect(again.phaseAt(env.clock.now), TimerPhase.running);
  });

  testWidgets('a timer no longer stored shows Timer ended', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(env, _card('long-gone')));
    await _flush(tester);
    expect(find.text('Timer ended'), findsOneWidget);
  });

  testWidgets('notifications off says the timer cannot ring', (
    WidgetTester tester,
  ) async {
    final CountdownTimer timer = await timers.start(
      length: const Duration(minutes: 5),
      name: 'Tea',
    );
    await tester.pumpWidget(
      _app(env, _card(timer.id), port: _DeniedReminders()),
    );
    await _flush(tester);
    expect(
      find.text("Notifications are off, so this can't ring"),
      findsOneWidget,
    );
  });

  testWidgets('large text on a small phone fits in light and dark', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final CountdownTimer timer = await timers.start(
      length: const Duration(hours: 1, minutes: 5, seconds: 9),
      name: 'Laundry',
    );
    for (final Brightness brightness in Brightness.values) {
      await tester.pumpWidget(
        _app(
          env,
          _card(timer.id),
          brightness: brightness,
          scale: 2,
          size: const Size(320, 700),
        ),
      );
      await tester.pump();
      expect(find.text('1:05:09'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$brightness overflowed');
    }
  });

  testWidgets('the screen reader gets the name and minutes, not seconds', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final CountdownTimer timer = await timers.start(
      length: const Duration(minutes: 5),
      name: 'Tea',
    );
    await tester.pumpWidget(_app(env, _card(timer.id)));
    await tester.pump();
    expect(find.bySemanticsLabel('Tea, 5 minutes left'), findsOneWidget);

    env.clock.advance(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.bySemanticsLabel('Tea, 5 minutes left'), findsOneWidget);
    expect(find.bySemanticsLabel('Tea, 4:59 left'), findsNothing);
    handle.dispose();
  });
}
