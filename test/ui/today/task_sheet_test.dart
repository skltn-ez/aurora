import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/task_sheet.dart';
import 'package:drift/drift.dart' hide Column, isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(Env env, Widget home) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AuroraThemeData.light(),
      home: Scaffold(body: home),
    ),
  );
}

Future<void> _openSheet(
  WidgetTester tester,
  Env env, {
  String? taskId,
  String? day,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      env,
      Builder(
        builder: (BuildContext context) => Center(
          child: TextButton(
            onPressed: () => showTaskSheet(context, taskId: taskId, day: day),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('Task sheet groups', () {
    testWidgets('shows group row and sets group at once for existing task', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final TaskGroup study = await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      );
      final Task task = await env.tasks.createTask(
        title: 'Essay',
        day: '2025-12-22',
      );

      await _openSheet(tester, env, taskId: task.id, day: '2025-12-22');

      expect(find.text('Group'), findsOneWidget);
      expect(find.text('None'), findsOneWidget);
      expect(find.text('Study'), findsOneWidget);
      expect(find.text('+ Add'), findsOneWidget);

      await tester.tap(find.text('Study'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final Task updated = (await tester.runAsync(
        () => env.db.select(env.db.tasks).getSingle(),
      ))!;
      expect(updated.groupId, study.id);
      expect(tester.takeException(), isNull);
    });

    testWidgets('unknown group id shows as None', (WidgetTester tester) async {
      final Env env = Env();
      addTearDown(env.close);
      final Task task = await env.tasks.createTask(
        title: 'Essay',
        day: '2025-12-22',
      );
      // Point at a group that does not exist.
      await (env.db.update(env.db.tasks)..where((t) => t.id.equals(task.id)))
          .write(const TasksCompanion(groupId: Value<String?>('missing')));

      await _openSheet(tester, env, taskId: task.id, day: '2025-12-22');

      expect(find.text('Group'), findsOneWidget);
      expect(find.bySemanticsLabel('Group None'), findsOneWidget);
      // No chip for the missing group, only None and + Add.
      expect(find.text('+ Add'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('+ Add creates group and puts existing task in it', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final Task task = await env.tasks.createTask(
        title: 'Essay',
        day: '2025-12-22',
      );

      await _openSheet(tester, env, taskId: task.id, day: '2025-12-22');
      await tester.tap(find.text('+ Add'));
      await tester.pumpAndSettle();

      expect(find.text('New group'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Study');
      await tester.pump();
      await tester.tap(find.text('Add Study'));
      await tester.pumpAndSettle();

      // Back on task sheet.
      expect(find.text('+ Add'), findsOneWidget);
      final List<TaskGroup> groups = (await tester.runAsync(
        () => env.groups.groups(),
      ))!;
      expect(groups.single.name, 'Study');
      final Task updated = (await tester.runAsync(
        () => env.db.select(env.db.tasks).getSingle(),
      ))!;
      expect(updated.groupId, groups.single.id);
      expect(tester.takeException(), isNull);
    });

    testWidgets('new task keeps selected group and saves it', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final TaskGroup study = await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      );

      await _openSheet(tester, env);

      await tester.enterText(find.byType(TextField).first, 'Essay');
      await tester.pump();
      await tester.tap(find.text('Study'));
      await tester.pump();
      await tester.tap(find.widgetWithText(AuroraPillButton, 'Add task'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final Task task = (await tester.runAsync(
        () => env.db.select(env.db.tasks).getSingle(),
      ))!;
      expect(task.title, 'Essay');
      expect(task.groupId, study.id);
      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
    });
  });
}
