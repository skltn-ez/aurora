// Written by the reviewer. Fix the screens, not this file.
import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/plan_sheet.dart';
import 'package:aurora/ui/today/task_sheet.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

const _today = '2025-12-22';

Future<Env> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final env = Env(now: DateTime.utc(2025, 12, 22, 9));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
      ],
      child: MaterialApp(theme: AuroraThemeData.light(), home: home),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await env.close();
  });
  return env;
}

Widget _opener(void Function(BuildContext context) open) => Scaffold(
  body: Builder(
    builder: (context) => Center(
      child: TextButton(
        onPressed: () => open(context),
        child: const Text('open'),
      ),
    ),
  ),
);

void main() {
  testWidgets('a daily task is on Today once and not repeated in Coming up', (
    tester,
  ) async {
    final env = await _pump(tester, const TodayPage());
    await env.tasks.createTask(title: 'Stretch', day: _today, repeat: 'day');
    await tester.pumpAndSettle();
    expect(find.text('Stretch'), findsOneWidget);
  });

  testWidgets(
    'a repeating task that is not due today shows its next day only',
    (tester) async {
      final env = await _pump(tester, const TodayPage());
      await env.tasks.createTask(
        title: 'Water plants',
        day: '2025-12-24',
        repeat: 'week',
      );
      await tester.pumpAndSettle();
      expect(find.text('Water plants'), findsOneWidget);
    },
  );

  testWidgets('an unfinished task from yesterday is still on Today', (
    tester,
  ) async {
    final env = await _pump(tester, const TodayPage());
    await env.tasks.createTask(title: 'Pay rent', day: '2025-12-21');
    await tester.pumpAndSettle();
    expect(find.text('Pay rent'), findsOneWidget);
  });

  testWidgets('looking at a later repeat does not move the whole series', (
    tester,
  ) async {
    late String id;
    final env = await _pump(
      tester,
      _opener((c) => showTaskSheet(c, taskId: id, day: '2025-12-25')),
    );
    id = (await env.tasks.createTask(
      title: 'Stretch',
      day: _today,
      repeat: 'day',
    )).id;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    final onToday = await env.tasks.occurrencesBetween(_today, _today);
    expect(onToday, hasLength(1));
    expect(onToday.single.task.day, _today);
  });

  testWidgets('Undo works after the sheet that added the task has closed', (
    tester,
  ) async {
    final env = await _pump(tester, _opener((c) => showTaskSheet(c)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Call mum');
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();
    expect(await env.tasks.occurrencesBetween(_today, _today), hasLength(1));
    // Something else changes before the tap: Undo must not undo that.
    await env.tasks.createTask(title: 'Other', day: _today, who: 'aurora');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final left = await env.tasks.occurrencesBetween(_today, _today);
    expect(left.map((o) => o.task.title), ['Other']);
  });

  testWidgets('accepting a plan closes the sheet, and Undo removes all of it', (
    tester,
  ) async {
    late Suggestion suggestion;
    final env = await _pump(
      tester,
      _opener((c) => showPlanSheet(c, suggestion)),
    );
    await env.suggestions.create(
      kind: 'task',
      title: 'Plan tomorrow',
      body: '',
      payload: {
        'rows': [
          {'title': 'Gym', 'day': _today},
          {'title': 'Read', 'day': _today},
        ],
      },
      who: 'aurora',
    );
    suggestion = (await env.db.select(env.db.suggestions).get()).single;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 2'));
    await tester.pumpAndSettle();
    expect(find.text('Add 2'), findsNothing, reason: 'the sheet should close');
    expect(await env.tasks.occurrencesBetween(_today, _today), hasLength(2));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await env.tasks.occurrencesBetween(_today, _today), isEmpty);
    expect(
      (await env.db.select(env.db.suggestions).get()).single.state,
      'open',
    );
  });

  testWidgets('done, then Undo with the sheet still open, stays undone', (
    tester,
  ) async {
    late String id;
    final env = await _pump(
      tester,
      _opener((c) => showTaskSheet(c, taskId: id, day: _today)),
    );
    id = (await env.tasks.createTask(title: 'Buy milk', day: _today)).id;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as done'));
    await tester.pumpAndSettle();
    await HistoryRepository(env.db, env.ctx).undoLatest();
    await tester.pumpAndSettle();
    if (find.byType(TextField).evaluate().isNotEmpty) {
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    }
    final o = (await env.tasks.occurrencesBetween(_today, _today)).single;
    expect(o.done, isFalse);
  });
}
