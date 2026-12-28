import 'package:aurora/agent/checkins/checkin_action.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/sheet_bits.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

/// Monday 2025-12-22, 09:00 UTC.
final DateTime _now = DateTime.utc(2025, 12, 22, 9);

Future<Env> _pump(
  WidgetTester tester,
  Widget home, {
  DateTime? now,
  Size size = const Size(900, 2600),
  double textScale = 1,
}) async {
  // A tall surface keeps every lazy ListView child built.
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env(now: now ?? _now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AuroraThemeData.light(),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child ?? const SizedBox(),
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await env.close();
  });
  return env;
}

Future<Suggestion> _storedSuggestion(Env env, String id) => (env.db.select(
  env.db.suggestions,
)..where((s) => s.id.equals(id))).getSingle();

Future<Task> _storedTask(Env env, String id) =>
    (env.db.select(env.db.tasks)..where((t) => t.id.equals(id))).getSingle();

/// One move from [fromDay] at [fromTime] to [toDay] at [toTime].
TaskMove _move(
  String title, {
  String fromDay = '2025-12-22',
  int? fromTime,
  String toDay = '2025-12-22',
  required int toTime,
}) => TaskMove(
  taskId: 'task-$title',
  title: title,
  fromDay: fromDay,
  fromTime: fromTime,
  toDay: toDay,
  toTime: toTime,
);

Future<Suggestion> _store(
  Env env, {
  required String title,
  String kind = 'task',
  required CheckInAction action,
}) => env.suggestions.create(
  kind: kind,
  title: title,
  body: 'A reason, in real numbers.',
  payload: <String, Object?>{'action': action.toJson()},
  who: 'aurora',
);

void main() {
  testWidgets('View on a move shows the change and changes nothing', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final List<Suggestion> accepted = <Suggestion>[];
    final Env env = await _pump(
      tester,
      TodayPage(onAccept: (Suggestion s) => accepted.add(s)),
    );
    final Task task = await env.tasks.createTask(
      title: 'Call mum',
      day: '2025-12-22',
      timeMinutes: 13 * 60,
      who: 'user',
    );
    final Suggestion suggestion = await env.suggestions.create(
      kind: 'task',
      title: 'Move a task that keeps slipping',
      body: 'You moved or missed 2 tasks at 1:00 pm.',
      payload: <String, Object?>{
        'action': MoveTasks(<TaskMove>[
          TaskMove(
            taskId: task.id,
            title: task.title,
            fromDay: '2025-12-22',
            fromTime: 13 * 60,
            toDay: '2025-12-22',
            toTime: 15 * 60,
          ),
        ]).toJson(),
      },
      who: 'aurora',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();

    // The sheet, not the data: title, the move's name and its span.
    expect(find.text('Move a task that keeps slipping'), findsWidgets);
    expect(find.text('Today, 1:00 pm to 3:00 pm'), findsOneWidget);
    expect(find.text('Move it'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    expect(accepted, isEmpty);

    final Task stored = await _storedTask(env, task.id);
    expect(stored.day, '2025-12-22');
    expect(stored.timeMinutes, 13 * 60);
    expect((await _storedSuggestion(env, suggestion.id)).state, 'open');
    handle.dispose();
  });

  testWidgets('Move it closes the sheet and accepts once', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final List<Suggestion> accepted = <Suggestion>[];
    final Env env = await _pump(
      tester,
      TodayPage(onAccept: (Suggestion s) => accepted.add(s)),
    );
    final Task task = await env.tasks.createTask(
      title: 'Call mum',
      day: '2025-12-22',
      timeMinutes: 13 * 60,
      who: 'user',
    );
    final Suggestion suggestion = await env.suggestions.create(
      kind: 'task',
      title: 'Move a task that keeps slipping',
      payload: <String, Object?>{
        'action': MoveTasks(<TaskMove>[
          TaskMove(
            taskId: task.id,
            title: task.title,
            fromDay: '2025-12-22',
            fromTime: 13 * 60,
            toDay: '2025-12-22',
            toTime: 15 * 60,
          ),
        ]).toJson(),
      },
      who: 'aurora',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move it'));
    await tester.pumpAndSettle();

    expect(find.text('Move it'), findsNothing);
    expect(accepted.length, 1);
    expect(accepted.single.id, suggestion.id);
    // A second tap cannot reach the closed sheet, so it stays at one.
    expect(find.bySemanticsLabel('View'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Not now and the close button close without changing anything', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final List<Suggestion> accepted = <Suggestion>[];
    final Env env = await _pump(
      tester,
      TodayPage(onAccept: (Suggestion s) => accepted.add(s)),
    );
    final Suggestion suggestion = await _store(
      env,
      title: 'Move a task that keeps slipping',
      action: MoveTasks(<TaskMove>[
        _move('Call mum', fromTime: 13 * 60, toTime: 15 * 60),
      ]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(find.text('Not now'), findsNothing);
    expect(accepted, isEmpty);
    expect((await _storedSuggestion(env, suggestion.id)).state, 'open');

    // The X does the same.
    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SheetCloseButton));
    await tester.pumpAndSettle();

    expect(find.text('Not now'), findsNothing);
    expect(accepted, isEmpty);
    expect((await _storedSuggestion(env, suggestion.id)).state, 'open');
    handle.dispose();
  });

  testWidgets('plan mornings lists each move without a time', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, TodayPage(onAccept: (Suggestion s) {}));
    await _store(
      env,
      title: 'Do the hard tasks before noon',
      action: PlanMornings(<TaskMove>[
        _move(
          'Water plants',
          fromDay: '2025-12-23',
          toDay: '2025-12-23',
          toTime: 540,
        ),
        _move(
          'Buy milk',
          fromDay: '2025-12-23',
          toDay: '2025-12-23',
          toTime: 540,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();

    expect(find.text('Water plants'), findsOneWidget);
    expect(find.text('Buy milk'), findsOneWidget);
    expect(find.text('Tomorrow, no time to 9:00 am'), findsNWidgets(2));
    expect(find.text('Move them'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a habit reminder shows none and its new time', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, TodayPage(onAccept: (Suggestion s) {}));
    await _store(
      env,
      title: 'Move Stretch to a time you keep',
      kind: 'habit',
      action: const SetHabitReminder(habitId: 'h1', from: null, to: 1170),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();

    expect(find.text('Reminder'), findsOneWidget);
    expect(find.text('None to 7:30 pm'), findsOneWidget);
    expect(find.text('Change it'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a habit reminder shows its old time', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, TodayPage(onAccept: (Suggestion s) {}));
    await _store(
      env,
      title: 'Move Stretch to a time you keep',
      kind: 'habit',
      action: const SetHabitReminder(habitId: 'h1', from: 480, to: 1170),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();

    expect(find.text('8:00 am to 7:30 pm'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a bill reminder shows the task it adds', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, TodayPage(onAccept: (Suggestion s) {}));
    await _store(
      env,
      title: 'Set a reminder for Rent',
      kind: 'money',
      action: const CreateBillReminder(
        billId: 'b1',
        billTitle: 'Rent',
        dueDay: '2025-12-23',
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();

    expect(find.text('Pay Rent'), findsOneWidget);
    expect(find.text('New task, Tomorrow, 9:00 am'), findsOneWidget);
    expect(find.text('Add it'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a category limit shows both amounts', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, TodayPage(onAccept: (Suggestion s) {}));
    await _store(
      env,
      title: 'Change the Groceries limit',
      kind: 'money',
      action: const SetCategoryLimit(
        categoryId: 'c1',
        from: 500000,
        to: 575000,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();

    expect(find.text('Monthly limit'), findsOneWidget);
    expect(find.text('Rs 5,000 to Rs 5,750'), findsOneWidget);
    expect(find.text('Change it'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a calorie goal shows both counts', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, TodayPage(onAccept: (Suggestion s) {}));
    await _store(
      env,
      title: 'Adjust your calorie goal',
      kind: 'food',
      action: const SetCalorieGoal(from: 2100, to: 2400),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();

    expect(find.text('Daily calories'), findsOneWidget);
    expect(find.text('2,100 kcal to 2,400 kcal'), findsOneWidget);
    expect(find.text('Change it'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('an open day suggestion opens the agenda and no sheet', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    var opened = 0;
    final List<Suggestion> accepted = <Suggestion>[];
    final Env env = await _pump(
      tester,
      TodayPage(
        onOpenAgenda: () => opened++,
        onAccept: (Suggestion s) => accepted.add(s),
      ),
    );
    final Suggestion suggestion = await _store(
      env,
      title: 'Tomorrow looks crowded',
      action: const OpenDay('2025-12-23'),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('View'));
    await tester.pumpAndSettle();

    expect(opened, 1);
    expect(accepted, isEmpty);
    expect(find.text('Change it'), findsNothing);
    expect(find.text('Not now'), findsNothing);
    expect((await _storedSuggestion(env, suggestion.id)).state, 'open');
    handle.dispose();
  });

  testWidgets('an open day suggestion has no View without an agenda', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, TodayPage(onAccept: (Suggestion s) {}));
    await _store(
      env,
      title: 'Tomorrow looks crowded',
      action: const OpenDay('2025-12-23'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tomorrow looks crowded'), findsOneWidget);
    expect(find.bySemanticsLabel('View'), findsNothing);
    expect(find.bySemanticsLabel('Dismiss suggestion'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('three moves fit a 360 wide screen at text scale 2', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(
      tester,
      TodayPage(onAccept: (Suggestion s) {}),
      size: const Size(360, 740),
      textScale: 2,
    );
    await _store(
      env,
      title: 'Move a task that keeps slipping',
      action: MoveTasks(<TaskMove>[
        _move(
          'Call the dentist about the appointment',
          fromTime: 13 * 60,
          toTime: 15 * 60,
        ),
        _move(
          'Water the plants',
          fromDay: '2025-12-23',
          fromTime: 8 * 60,
          toDay: '2025-12-24',
          toTime: 540,
        ),
        _move(
          'Buy milk',
          fromDay: '2025-12-23',
          toDay: '2025-12-23',
          toTime: 540,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    final Finder view = find.bySemanticsLabel('View');
    await tester.scrollUntilVisible(view, 200);
    await tester.ensureVisible(view);
    await tester.pumpAndSettle();
    await tester.tap(view);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Move them'), findsOneWidget);
    expect(find.text('Today, 1:00 pm to 3:00 pm'), findsOneWidget);
    handle.dispose();
  });
}
