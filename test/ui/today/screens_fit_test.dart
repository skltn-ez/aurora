/// Every Today and Habits screen and sheet with real-looking long data, at the
/// two phone sizes the brief names, both text scales and both themes.
///
/// A failure here is an overflow, an exception, or a main button that left the
/// screen. The Talk page has its own file, `test/ui/talk/talk_fit_test.dart`,
/// so this one needs no assistant or voice fakes.
library;

import 'dart:async';
import 'dart:io';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/habit_form.dart';
import 'package:aurora/ui/habits/habit_sheet.dart';
import 'package:aurora/ui/habits/habits_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/agenda_page.dart';
import 'package:aurora/ui/today/event_sheet.dart';
import 'package:aurora/ui/today/group_sheet.dart';
import 'package:aurora/ui/today/plan_sheet.dart';
import 'package:aurora/ui/today/task_sheet.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import '../shared/reachable_buttons.dart';

/// Sizes the brief names.
const List<Size> _sizes = <Size>[Size(360, 740), Size(411, 890)];

/// 60 letters with no spaces at all.
const String _unbroken =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZABCDEFGHIJKLMNOPQRSTUVWXYZABCDEFGH';

/// Five long words.
const String _fiveWords =
    'encyclopedia particularly extraordinarily unimaginable communication';

/// A day with seeded data.
const String _today = '2025-12-22';

/// Seeds data a real person would have: long names everywhere, timed and
/// repeating tasks, a group, events and habits of all three kinds.
Future<void> _seed(Env env) async {
  final TaskGroup work = await env.groups.createGroup(
    name: 'Work',
    color: kGroupColors.first.$2,
  );
  await env.tasks.createTask(
    title: _unbroken,
    day: _today,
    timeMinutes: 13 * 60,
    groupId: work.id,
  );
  await env.tasks.createTask(
    title: _fiveWords,
    day: _today,
    timeMinutes: 18 * 60 + 45,
    repeat: 'day',
  );
  await env.tasks.createTask(title: 'Water plants', day: _today);
  await env.tasks.createTask(
    title: 'Send the invoices',
    day: '2025-12-23',
    timeMinutes: 9 * 60 + 5,
  );
  await env.calendar.upsertEvent(
    title: _unbroken,
    day: _today,
    startMinutes: 10 * 60,
    endMinutes: 10 * 60 + 45,
    source: 'google',
  );
  await env.calendar.upsertEvent(
    title: _fiveWords,
    day: _today,
    startMinutes: 14 * 60,
    source: 'phone',
  );
  await env.calendar.upsertEvent(
    title: 'Lunch',
    day: '2025-12-24',
    startMinutes: 12 * 60,
    source: 'google',
  );
  await env.habits.createHabit(name: 'Read', kind: 'check');
  await env.habits.createHabit(
    name: _fiveWords,
    kind: 'count',
    goal: 8,
    unit: 'glasses',
  );
  await env.habits.createHabit(
    name: 'Wind down',
    kind: 'steps',
    steps: const <String>[_unbroken, 'Read a chapter'],
  );
}

/// The app shell every screen is pumped inside.
Widget _app(
  Env env,
  Widget home, {
  required Brightness brightness,
  required double textScale,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: home,
    ),
  );
}

/// A page with one button that opens a sheet with its own context.
Widget _opener(void Function(BuildContext context) open) {
  return Scaffold(
    body: Builder(
      builder: (BuildContext context) => Center(
        child: TextButton(
          onPressed: () => open(context),
          child: const Text('open'),
        ),
      ),
    ),
  );
}

/// Opens a sheet from the opener page and lets it settle.
Future<void> _openSheet(
  WidgetTester tester,
  Env env,
  void Function(BuildContext context) open, {
  required Brightness brightness,
  required double textScale,
}) async {
  await tester.pumpWidget(
    _app(env, _opener(open), brightness: brightness, textScale: textScale),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// A screen of this task: how to open it and the button that must stay on
/// screen once it is open.
class _Screen {
  const _Screen(this.name, this.pump, {this.button, this.semantic});

  final String name;
  final Future<void> Function(
    WidgetTester tester,
    Env env,
    Brightness brightness,
    double textScale,
  )
  pump;

  /// Main button text that has to sit inside the screen.
  final String? button;

  /// Or the main button's screen-reader label, for icon-only buttons.
  final String? semantic;
}

void main() {
  // The real font, like the habits layout test: the test font is far wider.
  setUpAll(() async {
    final Uint8List bytes = File('assets/fonts/AlbertSans.ttf')
        .readAsBytesSync();
    await (FontLoader(
      'Albert Sans',
    )..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)))).load();
  });

  final List<_Screen> screens = <_Screen>[
    _Screen('Today', (
      WidgetTester tester,
      Env env,
      Brightness brightness,
      double textScale,
    ) async {
      await tester.pumpWidget(
        _app(
          env,
          TodayPage(
            onOpenAgenda: () {},
            onOpenHabits: () {},
            onOpenSettings: () {},
            onOpenCalendars: () {},
            onOpenFood: () {},
            onOpenMoney: () {},
            onOpenTalk: () {},
            onOpenCamera: () {},
          ),
          brightness: brightness,
          textScale: textScale,
        ),
      );
      await tester.pumpAndSettle();
    }, semantic: 'Settings'),
    _Screen('Agenda', (
      WidgetTester tester,
      Env env,
      Brightness brightness,
      double textScale,
    ) async {
      await tester.pumpWidget(
        _app(
          env,
          AgendaPage(onBack: () {}, onOpenCalendars: () {}, onSyncNow: () {}),
          brightness: brightness,
          textScale: textScale,
        ),
      );
      await tester.pumpAndSettle();
    }, button: 'Sync now'),
    _Screen('new task sheet', (
      WidgetTester tester,
      Env env,
      Brightness brightness,
      double textScale,
    ) async {
      await _openSheet(
        tester,
        env,
        (BuildContext c) => unawaited(showTaskSheet(c)),
        brightness: brightness,
        textScale: textScale,
      );
    }, button: 'Add task'),
    _Screen('edit task sheet', (
      WidgetTester tester,
      Env env,
      Brightness brightness,
      double textScale,
    ) async {
      final List<TaskOccurrence> all = await env.tasks.occurrencesBetween(
        _today,
        '2025-12-23',
      );
      final TaskOccurrence first = all.firstWhere(
        (TaskOccurrence o) => o.task.title == _unbroken,
      );
      await _openSheet(
        tester,
        env,
        (BuildContext c) =>
            unawaited(showTaskSheet(c, taskId: first.task.id, day: first.day)),
        brightness: brightness,
        textScale: textScale,
      );
    }, button: 'Mark as done'),
    _Screen('event sheet', (
      WidgetTester tester,
      Env env,
      Brightness brightness,
      double textScale,
    ) async {
      final CalendarEvent? event = await env.calendar.byId(
        (await env.db.select(env.db.calendarEvents).get()).first.id,
      );
      await _openSheet(
        tester,
        env,
        (BuildContext c) => unawaited(showEventSheet(c, event!.id)),
        brightness: brightness,
        textScale: textScale,
      );
    }, button: 'Done'),
    _Screen('group sheet', (
      WidgetTester tester,
      Env env,
      Brightness brightness,
      double textScale,
    ) async {
      await _openSheet(
        tester,
        env,
        (BuildContext c) => unawaited(showGroupSheet(c)),
        brightness: brightness,
        textScale: textScale,
      );
    }, button: 'Give it a name first'),
    _Screen('plan sheet', (
      WidgetTester tester,
      Env env,
      Brightness brightness,
      double textScale,
    ) async {
      final Suggestion s = await env.suggestions.create(
        kind: 'task',
        title: _fiveWords,
        body: 'A short plan for tomorrow.',
        payload: <String, Object?>{
          'cta': 'Add them',
          'rows': <Object?>[
            <String, Object?>{
              'title': _unbroken,
              'sub': 'Tomorrow, 1:00 pm',
              'day': '2025-12-23',
            },
            <String, Object?>{'title': _fiveWords, 'sub': 'Tomorrow'},
          ],
        },
      );
      await _openSheet(
        tester,
        env,
        (BuildContext c) => unawaited(showPlanSheet(c, s)),
        brightness: brightness,
        textScale: textScale,
      );
    }, button: 'Add them'),
    _Screen('Habits', (
      WidgetTester tester,
      Env env,
      Brightness brightness,
      double textScale,
    ) async {
      await tester.pumpWidget(
        _app(
          env,
          const HabitsPage(),
          brightness: brightness,
          textScale: textScale,
        ),
      );
      await tester.pumpAndSettle();
    }, button: 'New habit'),
    _Screen('new habit sheet', (
      WidgetTester tester,
      Env env,
      Brightness brightness,
      double textScale,
    ) async {
      await _openSheet(
        tester,
        env,
        (BuildContext c) => unawaited(showHabitForm(c)),
        brightness: brightness,
        textScale: textScale,
      );
    }, button: 'Give it a name first'),
    _Screen('habit detail sheet', (
      WidgetTester tester,
      Env env,
      Brightness brightness,
      double textScale,
    ) async {
      final List<Habit> habits = await env.db.select(env.db.habits).get();
      final Habit habit = habits.firstWhere((Habit h) => h.name == _fiveWords);
      await _openSheet(
        tester,
        env,
        (BuildContext c) => unawaited(showHabitSheet(c, habit.id)),
        brightness: brightness,
        textScale: textScale,
      );
    }, button: 'Edit habit'),
  ];

  for (final Size size in _sizes) {
    for (final Brightness brightness in Brightness.values) {
      for (final double scale in const <double>[1.0, 2.0]) {
        final String label =
            '${size.width.round()}x${size.height.round()} '
            '${brightness.name} ${scale}x';

        for (final _Screen screen in screens) {
          testWidgets('${screen.name} fits, $label', (
            WidgetTester tester,
          ) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            final Env env = Env();
            addTearDown(env.close);
            await _seed(env);

            await screen.pump(tester, env, brightness, scale);
            if (tester.takeException() case final Object e) {
              fail('${screen.name} threw while pumping: $e');
            }

            final Finder? main = screen.button != null
                ? find.text(screen.button!)
                : screen.semantic != null
                ? find.bySemanticsLabel(screen.semantic!)
                : null;
            if (main != null) {
              expect(
                main,
                findsWidgets,
                reason: '${screen.name} shows its main button',
              );
              await tester.ensureVisible(main.first);
              await tester.pumpAndSettle();
              final Rect rect = tester.getRect(main.first);
              expect(
                rect.left,
                greaterThanOrEqualTo(-0.5),
                reason: '${screen.name} main button left the screen',
              );
              expect(
                rect.right,
                lessThanOrEqualTo(size.width + 0.5),
                reason: '${screen.name} main button left the screen',
              );
              expect(
                rect.top,
                greaterThanOrEqualTo(-0.5),
                reason: '${screen.name} main button left the screen',
              );
              expect(
                rect.bottom,
                lessThanOrEqualTo(size.height + 0.5),
                reason: '${screen.name} main button left the screen',
              );
            }
            expect(
              tester.takeException(),
              isNull,
              reason: '${screen.name} must not overflow at $label',
            );
            await expectReachableButtonsThroughout(tester, screen.name);
          });
        }
      }
    }
  }
}
