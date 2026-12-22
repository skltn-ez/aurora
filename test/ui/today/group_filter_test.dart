import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/habit_view.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/agenda_page.dart';
import 'package:aurora/ui/today/group_filter.dart';
import 'package:aurora/ui/today/plan_rows.dart';
import 'package:aurora/ui/today/today_cards.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

/// Monday 2025-12-22, 09:00 UTC.
final DateTime _now = DateTime.utc(2025, 12, 22, 9);

Task _task({
  required String id,
  required String title,
  String day = '2025-12-22',
  int? timeMinutes,
  String? groupId,
  bool done = false,
}) {
  return Task(
    id: id,
    title: title,
    day: day,
    timeMinutes: timeMinutes,
    reminderLeadMinutes: 0,
    repeat: '',
    groupId: groupId,
    done: done,
    source: 'user',
    createdAtUtc: '2025-12-22T09:00:00.000Z',
    updatedAtUtc: '2025-12-22T09:00:00.000Z',
  );
}

TaskOccurrence _occ(Task task, {String? day, bool? done}) => TaskOccurrence(
  task: task,
  day: day ?? task.day,
  done: done ?? task.done,
  repeats: false,
);

TaskGroup _group(String id, String name, int color) => TaskGroup(
  id: id,
  name: name,
  color: color,
  position: 0,
  createdAtUtc: '2025-12-22T09:00:00.000Z',
);

Future<Env> _pump(
  WidgetTester tester,
  Widget home, {
  Brightness brightness = Brightness.light,
  Size size = const Size(900, 2600),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final Env env = Env(now: _now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.dark
            ? AuroraThemeData.dark()
            : AuroraThemeData.light(),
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

/// [title] on the Today list, not in the What's next card above it.
Finder _onList(String title) =>
    find.descendant(of: find.byType(TaskListCard), matching: find.text(title));

void main() {
  group('group filter rules', () {
    test('todayGroupIds keeps only real groups with a task today in order', () {
      final Map<String, TaskGroup> groups = <String, TaskGroup>{
        'g1': _group('g1', 'Study', 0xFF7B4FD9),
        'g2': _group('g2', 'Work', 0xFF0E8A8A),
      };
      final List<TaskOccurrence> items = <TaskOccurrence>[
        _occ(_task(id: 't1', title: 'Read', groupId: 'g1')),
        _occ(_task(id: 't2', title: 'Plan', groupId: 'g2')),
        _occ(_task(id: 't3', title: 'Gym', groupId: 'missing')),
        _occ(_task(id: 't4', title: 'Call')),
      ];
      expect(todayGroupIds(items, groups), <String>['g1', 'g2']);
    });

    test('resolveTodayGroupSelection falls back to all when group is gone', () {
      expect(
        resolveTodayGroupSelection(
          selected: 'g1',
          availableGroupIds: <String>['g2'],
        ),
        'all',
      );
      expect(
        resolveTodayGroupSelection(
          selected: 'g2',
          availableGroupIds: <String>['g2'],
        ),
        'g2',
      );
      expect(
        resolveTodayGroupSelection(
          selected: 'all',
          availableGroupIds: <String>['g2'],
        ),
        'all',
      );
    });

    test('visibleTodayTasks filters by selected group', () {
      final List<TaskOccurrence> items = <TaskOccurrence>[
        _occ(_task(id: 't1', title: 'Read', groupId: 'g1')),
        _occ(_task(id: 't2', title: 'Plan', groupId: 'g2')),
      ];
      expect(visibleTodayTasks(items, 'all').map((o) => o.task.id), <String>[
        't1',
        't2',
      ]);
      expect(visibleTodayTasks(items, 'g1').map((o) => o.task.id), <String>[
        't1',
      ]);
    });

    test('showTodayGroupsButton needs two or more real groups', () {
      expect(showTodayGroupsButton(<String>[]), isFalse);
      expect(showTodayGroupsButton(<String>['g1']), isFalse);
      expect(showTodayGroupsButton(<String>['g1', 'g2']), isTrue);
    });

    test('agendaGroupIds keeps only real groups with a row in order', () {
      final Map<String, TaskGroup> groups = <String, TaskGroup>{
        'g1': _group('g1', 'Study', 0xFF7B4FD9),
        'g2': _group('g2', 'Work', 0xFF0E8A8A),
      };
      final List<PlanRow> rows = planRows(
        tasks: <TaskOccurrence>[
          _occ(_task(id: 't1', title: 'Read', timeMinutes: 600, groupId: 'g1')),
          _occ(
            _task(id: 't2', title: 'Old', timeMinutes: 700, groupId: 'missing'),
          ),
        ],
        events: const <AgendaItem>[],
        habits: const <HabitVm>[],
        bills: const <Bill>[],
        clock: AppClock(clock: () => _now, zoneName: 'UTC'),
        zone: 'UTC',
        calendarNames: const <String, String>{},
        currency: 'Rs',
        groups: groups,
      );
      expect(agendaGroupIds(rows, groups), <String>['g1']);
    });

    test(
      'agenda filter falls back to all and filters rows including earlier',
      () {
        final Map<String, TaskGroup> groups = <String, TaskGroup>{
          'g1': _group('g1', 'Study', 0xFF7B4FD9),
        };
        final List<PlanRow> rows = planRows(
          tasks: <TaskOccurrence>[
            _occ(
              _task(id: 't1', title: 'Read', timeMinutes: 600, groupId: 'g1'),
            ),
            _occ(_task(id: 't2', title: 'Pay rent', timeMinutes: 700)),
          ],
          events: <AgendaItem>[
            AgendaItem(
              key: 'e1',
              title: 'Dentist',
              day: '2025-12-22',
              isEvent: true,
              startMinutes: 800,
              endMinutes: 830,
            ),
          ],
          habits: const <HabitVm>[],
          bills: const <Bill>[],
          clock: AppClock(clock: () => _now, zoneName: 'UTC'),
          zone: 'UTC',
          calendarNames: const <String, String>{},
          currency: 'Rs',
          groups: groups,
        );
        expect(agendaHasEvents(rows), isTrue);
        expect(
          resolveAgendaGroupSelection(
            selected: 'gone',
            availableGroupIds: agendaGroupIds(rows, groups),
            hasEvents: true,
          ),
          'all',
        );
        expect(visibleAgendaRows(rows, 'events').map((r) => r.title), <String>[
          'Dentist',
        ]);
        expect(visibleAgendaRows(rows, 'g1').map((r) => r.title), <String>[
          'Read',
        ]);
      },
    );

    test('agendaEmptyText matches the design', () {
      expect(
        agendaEmptyText('all'),
        'Nothing coming up. Connect a calendar, or tell me something like "dentist tomorrow at 10".',
      );
      expect(
        agendaEmptyText('g1'),
        'Nothing coming up here. Pick All to see the rest.',
      );
    });
  });

  group('group filter UI', () {
    testWidgets('Today shows group dots, names and filters by group', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(tester, const TodayPage());
      final TaskGroup g1 = await env.groups.createGroup(
        name: 'Study',
        color: 0xFF7B4FD9,
      );
      final TaskGroup g2 = await env.groups.createGroup(
        name: 'Work',
        color: 0xFF0E8A8A,
      );
      await env.tasks.createTask(
        title: 'Read',
        day: '2025-12-22',
        groupId: g1.id,
      );
      await env.tasks.createTask(
        title: 'Email',
        day: '2025-12-22',
        groupId: g2.id,
      );
      await tester.pumpAndSettle();

      expect(find.text('Groups'), findsOneWidget);
      expect(find.text('Study'), findsWidgets);
      expect(find.text('Work'), findsWidgets);

      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();
      expect(find.text('Hide groups'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);

      await tester.tap(find.text('Study').first);
      await tester.pumpAndSettle();
      expect(_onList('Read'), findsOneWidget);
      expect(_onList('Email'), findsNothing);
      expect(find.text('Show all'), findsOneWidget);
      // Left count in header does not change with the filter.
      expect(find.textContaining('2 to do'), findsOneWidget);

      await tester.tap(find.text('Show all'));
      await tester.pumpAndSettle();
      expect(_onList('Read'), findsOneWidget);
      expect(_onList('Email'), findsOneWidget);
      expect(find.text('Groups'), findsOneWidget);
    });

    testWidgets('deleted group shows no dot/name and falls back to all', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(tester, const TodayPage());
      final TaskGroup g1 = await env.groups.createGroup(
        name: 'Study',
        color: 0xFF7B4FD9,
      );
      final TaskGroup g2 = await env.groups.createGroup(
        name: 'Work',
        color: 0xFF0E8A8A,
      );
      await env.tasks.createTask(
        title: 'Read',
        day: '2025-12-22',
        groupId: g1.id,
      );
      await env.tasks.createTask(
        title: 'Email',
        day: '2025-12-22',
        groupId: g2.id,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Study').first);
      await tester.pumpAndSettle();
      expect(_onList('Read'), findsOneWidget);
      expect(_onList('Email'), findsNothing);

      // Delete the selected group (tasks lose group) -> filter falls back to All.
      await env.groups.deleteGroup(g1.id);
      // Also delete the other so the button disappears; both tasks remain.
      await env.groups.deleteGroup(g2.id);
      await tester.pumpAndSettle();

      expect(_onList('Read'), findsOneWidget);
      expect(_onList('Email'), findsOneWidget);
      expect(find.text('Study'), findsNothing);
      expect(find.text('Work'), findsNothing);
      expect(find.text('Groups'), findsNothing);
    });

    testWidgets('group that empties while chosen falls back to All', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(tester, const TodayPage());
      final TaskGroup g1 = await env.groups.createGroup(
        name: 'Study',
        color: 0xFF7B4FD9,
      );
      final TaskGroup g2 = await env.groups.createGroup(
        name: 'Work',
        color: 0xFF0E8A8A,
      );
      final Task read = await env.tasks.createTask(
        title: 'Read',
        day: '2025-12-22',
        groupId: g1.id,
      );
      await env.tasks.createTask(
        title: 'Email',
        day: '2025-12-22',
        groupId: g2.id,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Study').first);
      await tester.pumpAndSettle();
      expect(_onList('Read'), findsOneWidget);
      expect(_onList('Email'), findsNothing);

      // Move the only Study task out of the group; Study no longer has tasks today.
      await env.tasks.setGroup(read.id, null);
      await tester.pumpAndSettle();

      expect(_onList('Read'), findsOneWidget);
      expect(_onList('Email'), findsOneWidget);
      // Falls back to All (no Show all state).
      expect(find.text('Show all'), findsNothing);
    });

    testWidgets('agenda group that empties while chosen falls back to All', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(tester, const AgendaPage(onBack: _noop));
      final TaskGroup g1 = await env.groups.createGroup(
        name: 'Study',
        color: 0xFF7B4FD9,
      );
      final Task read = await env.tasks.createTask(
        title: 'Read',
        day: '2025-12-22',
        timeMinutes: 10 * 60,
        groupId: g1.id,
      );
      await env.tasks.createTask(
        title: 'Email',
        day: '2025-12-22',
        timeMinutes: 11 * 60,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Study').first);
      await tester.pumpAndSettle();
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Email'), findsNothing);

      await env.tasks.setGroup(read.id, null);
      await tester.pumpAndSettle();

      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(
        find.text('Nothing coming up here. Pick All to see the rest.'),
        findsNothing,
      );
    });

    testWidgets(
      'agenda filters rows and shows empty text for a filtered group',
      (WidgetTester tester) async {
        final Env env = await _pump(tester, const AgendaPage(onBack: _noop));
        final TaskGroup g1 = await env.groups.createGroup(
          name: 'Study',
          color: 0xFF7B4FD9,
        );
        await env.tasks.createTask(
          title: 'Read',
          day: '2025-12-22',
          timeMinutes: 10 * 60,
          groupId: g1.id,
        );
        await env.calendar.upsertEvent(
          title: 'Dentist',
          day: '2025-12-22',
          startMinutes: 11 * 60,
          endMinutes: 12 * 60,
          source: 'phone',
        );
        await tester.pumpAndSettle();

        expect(find.text('All'), findsOneWidget);
        expect(find.text('Events'), findsOneWidget);
        expect(find.text('Study'), findsWidgets);

        await tester.tap(find.text('Events'));
        await tester.pumpAndSettle();
        expect(find.text('Dentist'), findsOneWidget);
        expect(find.text('Read'), findsNothing);

        await tester.tap(find.text('Study').first);
        await tester.pumpAndSettle();
        expect(find.text('Read'), findsOneWidget);
        expect(find.text('Dentist'), findsNothing);
      },
    );

    testWidgets('Today light 200% text 360px has no overflow', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(
        tester,
        const TodayPage(),
        brightness: Brightness.light,
        size: const Size(360, 1200),
        textScale: 2.0,
      );
      final TaskGroup g1 = await env.groups.createGroup(
        name: 'Study',
        color: 0xFF7B4FD9,
      );
      final TaskGroup g2 = await env.groups.createGroup(
        name: 'Work',
        color: 0xFF0E8A8A,
      );
      await env.tasks.createTask(
        title: 'Read a long chapter',
        day: '2025-12-22',
        groupId: g1.id,
      );
      await env.tasks.createTask(
        title: 'Email the team',
        day: '2025-12-22',
        groupId: g2.id,
      );
      await tester.pumpAndSettle();
      expect(find.text('Groups'), findsOneWidget);
      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();
      expect(find.text('All'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Today dark 200% text 360px has no overflow', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(
        tester,
        const TodayPage(),
        brightness: Brightness.dark,
        size: const Size(360, 1200),
        textScale: 2.0,
      );
      final TaskGroup g1 = await env.groups.createGroup(
        name: 'Study',
        color: 0xFF7B4FD9,
      );
      final TaskGroup g2 = await env.groups.createGroup(
        name: 'Work',
        color: 0xFF0E8A8A,
      );
      await env.tasks.createTask(
        title: 'Read a long chapter',
        day: '2025-12-22',
        groupId: g1.id,
      );
      await env.tasks.createTask(
        title: 'Email the team',
        day: '2025-12-22',
        groupId: g2.id,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();
      expect(find.text('All'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('agenda light 200% text 360px has no overflow', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(
        tester,
        const AgendaPage(onBack: _noop),
        brightness: Brightness.light,
        size: const Size(360, 1200),
        textScale: 2.0,
      );
      final TaskGroup g1 = await env.groups.createGroup(
        name: 'Study',
        color: 0xFF7B4FD9,
      );
      await env.tasks.createTask(
        title: 'Read',
        day: '2025-12-22',
        timeMinutes: 10 * 60,
        groupId: g1.id,
      );
      await env.calendar.upsertEvent(
        title: 'Dentist',
        day: '2025-12-22',
        startMinutes: 11 * 60,
        endMinutes: 12 * 60,
        source: 'phone',
      );
      await tester.pumpAndSettle();
      expect(find.text('All'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('agenda dark 200% text 360px has no overflow', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(
        tester,
        const AgendaPage(onBack: _noop),
        brightness: Brightness.dark,
        size: const Size(360, 1200),
        textScale: 2.0,
      );
      final TaskGroup g1 = await env.groups.createGroup(
        name: 'Study',
        color: 0xFF7B4FD9,
      );
      await env.tasks.createTask(
        title: 'Read',
        day: '2025-12-22',
        timeMinutes: 10 * 60,
        groupId: g1.id,
      );
      await env.calendar.upsertEvent(
        title: 'Dentist',
        day: '2025-12-22',
        startMinutes: 11 * 60,
        endMinutes: 12 * 60,
        source: 'phone',
      );
      await tester.pumpAndSettle();
      expect(find.text('All'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

void _noop() {}
