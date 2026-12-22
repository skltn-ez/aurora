import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/agenda_page.dart';
import 'package:aurora/ui/today/calendar_names.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Future<Env> _pump(
  WidgetTester tester,
  Widget home, {
  DateTime? now,
  ThemeData? theme,
  Size size = const Size(900, 1200),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env(now: now ?? DateTime.utc(2025, 12, 22, 9));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
        calendarNamesProvider.overrideWith(
          (Ref ref) => Stream<Map<String, String>>.value(const <String, String>{
            'c1': 'Work',
          }),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme ?? AuroraThemeData.light(),
        darkTheme: AuroraThemeData.dark(),
        home: home,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await env.close();
  });
  return env;
}

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('Agenda kinds', () {
    testWidgets('shows task, bill, habit and event rows with labels (light)', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(tester, const AgendaPage());
      final Task task = await env.tasks.createTask(
        title: 'Call mum',
        day: '2025-12-22',
        timeMinutes: 10 * 60,
        who: 'user',
      );
      final Task billTask = await env.tasks.createTask(
        title: 'Pay rent',
        day: '2025-12-22',
        timeMinutes: 11 * 60,
        who: 'user',
      );
      await env.money.addBill(
        title: 'Rent',
        amountMinor: 45000,
        dueDay: '2025-12-22',
        taskId: billTask.id,
        who: 'user',
      );
      await env.habits.createHabit(
        name: 'Read',
        kind: 'count',
        goal: 10,
        unit: 'pages',
        weekdays: <int>{0, 1, 2, 3, 4, 5, 6},
        reminderMinutes: 12 * 60,
        timeZone: 'UTC',
        who: 'user',
      );
      await env.calendar.upsertEvent(
        title: 'Dentist',
        day: '2025-12-22',
        startMinutes: 13 * 60,
        endMinutes: 14 * 60,
        source: 'c1',
        who: 'user',
      );
      await _settle(tester);

      expect(find.text('Call mum'), findsOneWidget);
      expect(find.text('Pay rent'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Dentist'), findsOneWidget);
      expect(find.bySemanticsLabel('Mark as done: Call mum'), findsOneWidget);
      expect(find.bySemanticsLabel('Mark as paid: Pay rent'), findsOneWidget);
      expect(find.bySemanticsLabel('Event'), findsOneWidget);
      expect(find.text('Bill, Rs 450'), findsOneWidget);
      expect(find.textContaining('Habit,'), findsOneWidget);
      expect(find.textContaining('Until 2:00 pm'), findsOneWidget);
      expect(task.title, 'Call mum');
    });

    testWidgets('shows kinds in dark theme', (WidgetTester tester) async {
      final Env env = await _pump(
        tester,
        const AgendaPage(),
        theme: AuroraThemeData.dark(),
      );
      await env.tasks.createTask(
        title: 'Call mum',
        day: '2025-12-22',
        timeMinutes: 10 * 60,
        who: 'user',
      );
      final Task billTask = await env.tasks.createTask(
        title: 'Pay rent',
        day: '2025-12-22',
        timeMinutes: 11 * 60,
        who: 'user',
      );
      await env.money.addBill(
        title: 'Rent',
        amountMinor: 45000,
        dueDay: '2025-12-22',
        taskId: billTask.id,
        who: 'user',
      );
      await env.habits.createHabit(
        name: 'Meditate',
        kind: 'check',
        weekdays: <int>{0, 1, 2, 3, 4, 5, 6},
        reminderMinutes: 12 * 60,
        timeZone: 'UTC',
        who: 'user',
      );
      await env.calendar.upsertEvent(
        title: 'Standup',
        day: '2025-12-22',
        startMinutes: 13 * 60,
        endMinutes: 14 * 60,
        source: 'c1',
        who: 'user',
      );
      await _settle(tester);

      expect(find.text('Call mum'), findsOneWidget);
      expect(find.text('Pay rent'), findsOneWidget);
      expect(find.text('Meditate'), findsOneWidget);
      expect(find.text('Standup'), findsOneWidget);
      expect(find.bySemanticsLabel('Event'), findsOneWidget);
    });

    testWidgets('late rule at exact minute and fold rules', (
      WidgetTester tester,
    ) async {
      // 10:00 exactly: task at 10:00 is not late. Task at 09:59 is late.
      final Env env = await _pump(
        tester,
        const AgendaPage(),
        now: DateTime.utc(2025, 12, 22, 10, 0),
      );
      await env.tasks.createTask(
        title: 'Exact',
        day: '2025-12-22',
        timeMinutes: 10 * 60,
        who: 'user',
      );
      await env.tasks.createTask(
        title: 'Past due',
        day: '2025-12-22',
        timeMinutes: 9 * 60 + 59,
        who: 'user',
      );
      final Task done = await env.tasks.createTask(
        title: 'Done one',
        day: '2025-12-22',
        timeMinutes: 8 * 60,
        who: 'user',
      );
      await env.tasks.setDone(done.id, '2025-12-22', true);
      await env.calendar.upsertEvent(
        title: 'Ended meeting',
        day: '2025-12-22',
        startMinutes: 8 * 60,
        endMinutes: 9 * 60,
        source: 'c1',
        who: 'user',
      );
      await _settle(tester);

      // Past due is late and visible (not folded).
      expect(find.text('Past due'), findsOneWidget);
      expect(find.text('Late'), findsOneWidget);
      // Exact is not late.
      expect(find.text('Exact'), findsOneWidget);
      expect(find.text('Earlier today, 2'), findsOneWidget);
      expect(find.text('Done one'), findsNothing);
      expect(find.text('Ended meeting'), findsNothing);
      await tester.tap(find.text('Earlier today, 2'));
      await _settle(tester);
      expect(find.text('Done one'), findsOneWidget);
      expect(find.text('Ended meeting'), findsOneWidget);
    });

    testWidgets('bill paid from the list', (WidgetTester tester) async {
      final Env env = await _pump(
        tester,
        const AgendaPage(),
        now: DateTime.utc(2025, 12, 22, 9),
      );
      final Task billTask = await env.tasks.createTask(
        title: 'Internet bill',
        day: '2025-12-22',
        timeMinutes: 10 * 60,
        who: 'user',
      );
      await env.money.addBill(
        title: 'Internet',
        amountMinor: 120000,
        dueDay: '2025-12-22',
        taskId: billTask.id,
        who: 'user',
      );
      await _settle(tester);

      expect(
        find.bySemanticsLabel('Mark as paid: Internet bill'),
        findsOneWidget,
      );
      await tester.tap(find.bySemanticsLabel('Mark as paid: Internet bill'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await _settle(tester);

      // Bill becomes paid/settled; task gets marked done by payBill.
      final List<Bill> all = await (env.db.select(env.db.bills).get());
      final Bill bill = all.firstWhere((Bill b) => b.taskId == billTask.id);
      expect(bill.settled, isTrue);
      // Let the toast timer finish.
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('habit tapped from the list toggles check habit', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(
        tester,
        const AgendaPage(),
        now: DateTime.utc(2025, 12, 22, 9),
      );
      final Habit habit = await env.habits.createHabit(
        name: 'Stretch',
        kind: 'check',
        weekdays: <int>{0, 1, 2, 3, 4, 5, 6},
        reminderMinutes: 8 * 60,
        timeZone: 'UTC',
        who: 'user',
      );
      await _settle(tester);

      expect(find.text('Stretch'), findsOneWidget);
      // Tap the habit ring (semantic label contains name).
      final Finder mark = find.byWidgetPredicate(
        (w) => w is Semantics && (w.properties.label ?? '').contains('Stretch'),
      );
      expect(mark, findsWidgets);
      await tester.tap(mark.first);
      await _settle(tester);

      final HabitEntry? entry = await env.habits.entryOn(
        habit.id,
        '2025-12-22',
      );
      expect((entry?.value ?? 0) > 0, isTrue);
    });

    testWidgets('any time task shows Any time and is last', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(
        tester,
        const AgendaPage(),
        now: DateTime.utc(2025, 12, 22, 9),
      );
      await env.tasks.createTask(
        title: 'Timed',
        day: '2025-12-22',
        timeMinutes: 9 * 60,
        who: 'user',
      );
      await env.tasks.createTask(
        title: 'No time',
        day: '2025-12-22',
        who: 'user',
      );
      await _settle(tester);

      expect(find.text('Any time'), findsOneWidget);
      expect(find.text('No time'), findsOneWidget);
      // No time should appear after timed.
      final Offset timed = tester.getTopLeft(find.text('Timed'));
      final Offset any = tester.getTopLeft(find.text('No time'));
      expect(any.dy, greaterThan(timed.dy));
    });

    testWidgets('empty day shows empty message', (WidgetTester tester) async {
      await _pump(
        tester,
        const AgendaPage(),
        now: DateTime.utc(2025, 12, 22, 9),
      );
      await _settle(tester);
      expect(
        find.text(
          "Nothing with a time yet. Connect a calendar, or tell me something like \"dentist tomorrow at 10\".",
        ),
        findsOneWidget,
      );
    });

    testWidgets('renders at 200% text and 360px width without overflow', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(
        tester,
        const MediaQuery(
          data: MediaQueryData(
            size: Size(360, 800),
            textScaler: TextScaler.linear(2.0),
          ),
          child: AgendaPage(),
        ),
        size: const Size(360, 800),
      );
      await env.tasks.createTask(
        title: 'A very long task title that should wrap nicely',
        day: '2025-12-22',
        timeMinutes: 10 * 60,
        who: 'user',
      );
      final Task billTask = await env.tasks.createTask(
        title: 'Pay electricity bill',
        day: '2025-12-22',
        timeMinutes: 11 * 60,
        who: 'user',
      );
      await env.money.addBill(
        title: 'Electricity',
        amountMinor: 120000,
        dueDay: '2025-12-22',
        taskId: billTask.id,
        who: 'user',
      );
      await _settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Pay electricity bill'), findsOneWidget);
    });

    testWidgets('midnight boundary uses today key', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(
        tester,
        const AgendaPage(),
        now: DateTime.utc(2025, 12, 23, 0, 0),
      );
      await env.tasks.createTask(
        title: 'Midnight task',
        day: '2025-12-23',
        timeMinutes: 0,
        who: 'user',
      );
      await _settle(tester);
      expect(find.text('Midnight task'), findsOneWidget);
      expect(find.text('12:00 am'), findsOneWidget);
    });
  });
}
