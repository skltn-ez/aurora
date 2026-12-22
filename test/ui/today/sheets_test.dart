import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/calendar_names.dart';
import 'package:aurora/ui/today/event_sheet.dart';
import 'package:aurora/ui/today/plan_sheet.dart';
import 'package:aurora/ui/today/task_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

final DateTime _now = DateTime.utc(2025, 12, 22, 9);

/// A page with one button that opens [open] with its own context.
Widget _opener(
  void Function(BuildContext context) open, {
  String label = 'open',
}) {
  return Scaffold(
    body: Builder(
      builder: (BuildContext context) => Center(
        child: TextButton(onPressed: () => open(context), child: Text(label)),
      ),
    ),
  );
}

Future<Env> _pump(WidgetTester tester, Widget home) async {
  // Tall enough that the sheet's bottom button is always on screen.
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env(now: _now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AuroraThemeData.light(),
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

void main() {
  testWidgets('new task sheet creates a task on the chosen day', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(
      tester,
      _opener((BuildContext context) => showTaskSheet(context)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Task name'), findsOneWidget);
    expect(find.text('Add task'), findsOneWidget);
    expect(find.text('Repeat'), findsOneWidget);
    expect(find.text('Never'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Call the dentist');
    await tester.tap(find.bySemanticsLabel('Day Tomorrow'));
    await tester.tap(find.bySemanticsLabel('Add a time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();

    final List<TaskOccurrence> tomorrow = await env.tasks.occurrencesBetween(
      '2025-12-23',
      '2025-12-23',
    );
    expect(tomorrow.single.task.title, 'Call the dentist');
    // "Add a time" uses the default reminder setting (9:00 am).
    expect(tomorrow.single.timeMinutes, 9 * 60);
    expect(find.text('Task name'), findsNothing);
  });

  testWidgets('empty title closes without creating a task', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(
      tester,
      _opener((BuildContext context) => showTaskSheet(context)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();

    final List<Task> all = await env.db.select(env.db.tasks).get();
    expect(all, isEmpty);
    expect(find.text('Task name'), findsNothing);
  });

  testWidgets('existing task sheet edits and marks done', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, const Scaffold());
    final Task task = await env.tasks.createTask(
      title: 'Water plants',
      day: '2025-12-22',
      who: 'user',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(env.db),
          appClockProvider.overrideWithValue(env.ctx),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AuroraThemeData.light(),
          home: _opener(
            (BuildContext context) =>
                showTaskSheet(context, taskId: task.id, day: '2025-12-22'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Water plants'), findsOneWidget);
    expect(find.text('Mark as done'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Mark as done'));
    await tester.pumpAndSettle();

    final List<TaskOccurrence> updated = await env.tasks.occurrencesBetween(
      '2025-12-22',
      '2025-12-22',
    );
    expect(updated.single.done, isTrue);
    // Toggling done keeps the sheet open, now offering the reverse.
    expect(find.text('Mark as not done'), findsOneWidget);
  });

  testWidgets('event sheet shows details and can move calendars', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, const Scaffold());
    final CalendarEvent dentist = await env.calendar.upsertEvent(
      title: 'Dentist',
      day: '2025-12-22',
      startMinutes: 10 * 60,
      endMinutes: 10 * 60 + 45,
      source: 'google',
      who: 'user',
    );
    await env.calendar.upsertEvent(
      title: 'Lunch',
      day: '2025-12-22',
      startMinutes: 13 * 60,
      source: 'phone',
      who: 'user',
    );
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          databaseProvider.overrideWithValue(env.db),
          appClockProvider.overrideWithValue(env.ctx),
          // Writing is off in the app; this test checks the move choice.
          calendarWritesEnabledProvider.overrideWithValue(true),
          calendarNamesProvider.overrideWith(
            (Ref ref) => Stream<Map<String, String>>.value(const {
              'google': 'Google Calendar',
              'phone': 'Phone calendar',
            }),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AuroraThemeData.light(),
          home: _opener(
            (BuildContext context) => showEventSheet(context, dentist.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Dentist'), findsOneWidget);
    expect(find.text('Today, 10:00 am to 10:45 am'), findsOneWidget);
    expect(find.text('Remind me this early'), findsOneWidget);
    expect(find.text('Keep it in'), findsOneWidget);
    expect(
      find.text('Picking another calendar moves the event there.'),
      findsOneWidget,
    );

    await tester.tap(find.bySemanticsLabel('Keep it in Phone calendar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    final CalendarEvent? moved = await env.calendar.byId(dentist.id);
    expect(moved?.source, 'phone');
    expect(find.text('Dentist'), findsNothing);
  });

  testWidgets('plan sheet applies the chosen rows and accepts', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, const Scaffold());
    final Suggestion suggestion = await env.suggestions.create(
      kind: 'task',
      title: 'Plan the week',
      body: 'Three easy wins.',
      payload: <String, Object?>{
        'rows': <Object?>[
          <String, Object?>{'title': 'Gym', 'timeMinutes': 18 * 60},
          <String, Object?>{'title': 'Walk the dog'},
        ],
      },
      who: 'aurora',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(env.db),
          appClockProvider.overrideWithValue(env.ctx),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AuroraThemeData.light(),
          home: _opener(
            (BuildContext context) => showPlanSheet(context, suggestion),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Plan the week'), findsOneWidget);
    expect(find.text('Three easy wins.'), findsOneWidget);
    expect(find.text('Gym'), findsOneWidget);
    expect(find.text('Walk the dog'), findsOneWidget);
    expect(find.text('Add 2'), findsOneWidget);

    // Untick one row; the button count follows the chosen rows.
    await tester.tap(find.bySemanticsLabel('Walk the dog'));
    await tester.pumpAndSettle();
    expect(find.text('Add 1'), findsOneWidget);

    await tester.tap(find.text('Add 1'));
    await tester.pumpAndSettle();

    final List<TaskOccurrence> created = await env.tasks.occurrencesBetween(
      '2025-12-22',
      '2025-12-23',
    );
    expect(created.map((o) => o.task.title).toList(), <String>['Gym']);
    expect(created.single.timeMinutes, 18 * 60);
    final Suggestion? after = await (env.db.select(
      env.db.suggestions,
    )..where((s) => s.id.equals(suggestion.id))).getSingleOrNull();
    expect(after?.state, 'accepted');
  });
}
