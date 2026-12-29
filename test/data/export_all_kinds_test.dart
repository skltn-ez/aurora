import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

const _oddText = '😀 नमस्ते "quoted"\n';
final _longText = 'x' * 10000;

void main() {
  late Env source;

  setUp(() => source = Env(now: DateTime.utc(2026, 12, 23, 13)));
  tearDown(() => source.close());

  test('export restores every included table column and preserves long text', () async {
    await _seedCopyData(source);
    final json = await source.export.exportJson();
    final copy = jsonDecode(json) as Map<String, dynamic>;
    final data = copy['data'] as Map<String, dynamic>;

    // Calendar events are deliberately excluded from restore: their source
    // comments say the phone calendar is read again. All other database tables
    // are copied; this list prevents a new table being silently ignored.
    final copiedTables = <String, TableInfo<Table, Object?>>{
      'settings': source.db.settings,
      'categories': source.db.categories,
      'taskGroups': source.db.taskGroups,
      'tasks': source.db.tasks,
      'taskCompletions': source.db.taskCompletions,
      'habits': source.db.habits,
      'habitSteps': source.db.habitSteps,
      'habitEntries': source.db.habitEntries,
      'meals': source.db.meals,
      'mealItems': source.db.mealItems,
      'transactions': source.db.transactions,
      'bills': source.db.bills,
      'calendarEvents': source.db.calendarEvents,
      'chatMessages': source.db.chatMessages,
      'suggestions': source.db.suggestions,
      'memoryFacts': source.db.memoryFacts,
      'memoryProposals': source.db.memoryProposals,
      'wishes': source.db.wishes,
      'wishEntries': source.db.wishEntries,
      'changeLog': source.db.changeLogs,
      'changeTargets': source.db.changeTargets,
    };
    final allSchemaTables = source.db.allTables
        .map((table) => table.actualTableName)
        .toSet();
    // The two sync tables describe this device's place online, not the
    // user's data, and never travel in an export.
    const syncTables = {'sync_marks', 'sync_state'};
    expect(
      allSchemaTables.difference({
        ...copiedTables.values.map((table) => table.actualTableName),
        ...syncTables,
      }),
      isEmpty,
      reason:
          'every current table must be copied or have a code-comment reason',
    );
    expect(
      allSchemaTables.intersection(syncTables),
      syncTables,
      reason: 'the sync tables are still expected by this test',
    );
    expect(data.keys.toSet(), copiedTables.keys.toSet());

    final empty = Env(now: DateTime.utc(2026, 12, 24));
    addTearDown(empty.close);
    await empty.db.transaction(() async {
      await empty.db.delete(empty.db.taskCompletions).go();
      await empty.db.delete(empty.db.habitEntries).go();
      await empty.db.delete(empty.db.habitSteps).go();
      await empty.db.delete(empty.db.habits).go();
      await empty.db.delete(empty.db.mealItems).go();
      await empty.db.delete(empty.db.meals).go();
      await empty.db.delete(empty.db.transactions).go();
      await empty.db.delete(empty.db.bills).go();
      await empty.db.delete(empty.db.calendarEvents).go();
      await empty.db.delete(empty.db.chatMessages).go();
      await empty.db.delete(empty.db.suggestions).go();
      await empty.db.delete(empty.db.memoryProposals).go();
      await empty.db.delete(empty.db.memoryFacts).go();
      await empty.db.delete(empty.db.changeTargets).go();
      await empty.db.delete(empty.db.changeLogs).go();
      await empty.db.delete(empty.db.tasks).go();
      await empty.db.delete(empty.db.taskGroups).go();
      await empty.db.delete(empty.db.categories).go();
      await empty.db.delete(empty.db.settings).go();
    });
    await RestoreService(empty.db).restore(json);
    final restored = jsonDecode(
      await ExportService(empty.db, empty.ctx).exportJson(),
    ) as Map<String, dynamic>;
    final restoredData = restored['data'] as Map<String, dynamic>;

    for (final entry in copiedTables.entries) {
      final table = entry.value;
      final names = table.$columns.map(_jsonFieldName).toSet();
      final exportedRows = (data[entry.key] as List)
          .cast<Map<String, dynamic>>();
      expect(exportedRows, isNotEmpty, reason: '${entry.key} has rows');
      expect(
        exportedRows.length,
        greaterThanOrEqualTo(2),
        reason: '${entry.key} needs multiple representative rows',
      );
      expect(
        exportedRows.every((row) => row.keys.toSet().containsAll(names)),
        isTrue,
        reason: '${entry.key} export includes every Drift column $names',
      );
      if (entry.key == 'calendarEvents') {
        expect(
          restoredData[entry.key],
          isEmpty,
          reason: 'the phone calendar is read again, never restored',
        );
      } else {
        final restoredRows = (restoredData[entry.key] as List)
            .cast<Map<String, dynamic>>();
        expect(_canonicalRows(restoredRows), _canonicalRows(exportedRows));
      }
    }

    // Every nullable DB column is exercised in both states across the fixture.
    for (final table in copiedTables.values) {
      final key = copiedTables.entries
          .firstWhere((entry) => identical(entry.value, table))
          .key;
      final nullableColumns = table.$columns
          .where((column) => column.$nullable)
          .map(_jsonFieldName);
      for (final column in nullableColumns) {
        final values = (data[key] as List)
            .cast<Map<String, dynamic>>()
            .map((row) => row[column])
            .toList();
        expect(
          values.contains(null),
          isTrue,
          reason: '$key.$column is empty once',
        );
        expect(
          values.any((value) => value != null),
          isTrue,
          reason: '$key.$column is set once',
        );
      }
    }

    final allJson = jsonEncode(data);
    final escaped = jsonEncode(_oddText);
    expect(allJson, contains(escaped.substring(1, escaped.length - 1)));
    expect(allJson, contains(_longText));
  });

  test(
    'older habit rows without repeat keys restore with null values',
    () async {
      final habit = Habit(
        id: 'old-habit',
        name: 'Older',
        kind: 'check',
        goal: null,
        unit: null,
        weekdays: '0,1,2,3,4,5,6',
        reminderMinutes: null,
        timeZone: null,
        reminderEveryMinutes: null,
        reminderUntilMinutes: null,
        auto: false,
        note: '',
        atMost: false,
        gapNudge: true,
        source: 'user',
        createdAtUtc: '2026-01-01T00:00:00.000Z',
        updatedAtUtc: '2026-01-01T00:00:00.000Z',
      );
      final data = <String, Object?>{
        'habits': [
          habit.toJson()
            ..remove('reminderEveryMinutes')
            ..remove('reminderUntilMinutes'),
        ],
      };
      final json = jsonEncode({'app': 'aurora', 'version': 1, 'data': data});
      await RestoreService(source.db).restore(json);
      final restored = await source.db.select(source.db.habits).getSingle();
      expect(restored.reminderEveryMinutes, isNull);
      expect(restored.reminderUntilMinutes, isNull);
    },
  );
}

Future<void> _seedCopyData(Env env) async {
  final day = env.ctx.today();
  final group1 = await env.groups.createGroup(
    name: 'Study',
    color: kGroupColors.first.$2,
  );
  await env.groups.createGroup(name: 'Other', color: kGroupColors.last.$2);
  for (var i = 0; i < 2; i++) {
    final task = await env.tasks.createTask(
      title: i == 0 ? '$_oddText$_longText' : 'Repeat',
      day: day,
      timeMinutes: i == 0 ? 60 : null,
      reminderLeadMinutes: i,
      repeat: i == 0 ? 'week' : '',
      groupId: i == 0 ? group1.id : null,
      timeZone: i == 0 ? 'Asia/Kolkata' : null,
    );
    if (i == 0) {
      await env.tasks.setDone(task.id, day, true);
      await env.db
          .into(env.db.taskCompletions)
          .insert(
            TaskCompletion(
              taskId: task.id,
              day: addDays(day, 1),
              done: false,
              atUtc: '2026-12-23T13:00:00Z',
            ),
          );
      await env.db
          .into(env.db.taskCompletions)
          .insert(
            TaskCompletion(
              taskId: task.id,
              day: addDays(day, 2),
              done: false,
              atUtc: null,
            ),
          );
    }
  }
  await env.habits.createHabit(
    name: 'Check',
    kind: 'check',
    reminderMinutes: 60,
    reminderEveryMinutes: 120,
    reminderUntilMinutes: 600,
    timeZone: 'UTC',
  );
  final count = await env.habits.createHabit(
    name: 'Count',
    kind: 'count',
    goal: 3,
    unit: 'cups',
    reminderMinutes: 90,
    reminderEveryMinutes: 180,
    reminderUntilMinutes: 630,
  );
  final steps = await env.habits.createHabit(
    name: 'Routine',
    kind: 'steps',
    steps: const ['Stretch', 'Walk'],
  );
  await env.habits.setEntry(habitId: count.id, day: day, value: 2);
  await env.habits.setEntry(
    habitId: steps.id,
    day: day,
    value: 1,
    doneSteps: const {0},
  );
  await env.food.createMeal(
    day: day,
    mealType: 'Lunch',
    note: _oddText,
    items: const [MealItemDraft(name: 'Rice', kcal: 180)],
  );
  await env.food.createMeal(
    day: addDays(day, 1),
    mealType: 'Dinner',
    note: _longText,
    items: const [MealItemDraft(name: 'Dal', kcal: 220)],
  );
  final category = await env.money.createCategory(
    name: 'Personal',
    kind: 'expense',
    monthlyLimitMinor: 10000,
  );
  await env.money.createCategory(name: 'Bonus', kind: 'income');
  await env.money.addTransaction(
    day: day,
    kind: 'expense',
    amountMinor: 1234,
    categoryId: category.id,
    note: _oddText,
  );
  await env.money.addTransaction(day: day, kind: 'income', amountMinor: 4321);
  await env.memory.add(text: 'Likes tea', topic: MemoryTopics.food);
  await env.memory.add(text: 'Likes quiet', topic: MemoryTopics.talk);
  await env.memory.propose(text: 'Tea after lunch', topic: 'food');
  await env.memory.propose(text: 'Walk each day', topic: 'routine');
  await env.settings.setString('unicodeSetting', _oddText);
  await env.settings.setString('longSetting', _longText);
  await env.chat.addMessage(who: 'me', body: _oddText);
  await env.chat.addMessage(
    who: 'card',
    kind: 'task',
    payload: const {'text': 'Card'},
  );
  await env.db
      .into(env.db.chatMessages)
      .insert(
        ChatMessage(
          id: 'null-body',
          seq: 99,
          atUtc: '2026-12-23T13:00:00Z',
          who: 'text',
          body: null,
          kind: null,
          payload: null,
        ),
      );
  await env.suggestions.create(
    kind: 'task',
    title: 'A',
    body: 'B',
    day: day,
    payload: const {'x': 1},
  );
  await env.suggestions.create(kind: 'food', title: 'C', body: 'D');
  await env.db
      .into(env.db.bills)
      .insert(
        Bill(
          id: 'bill-set',
          title: _oddText,
          amountMinor: 100,
          dueDay: day,
          taskId: (await env.db.select(env.db.tasks).get()).first.id,
          settled: true,
          settledAtUtc: '2026-12-23T13:00:00Z',
          createdAtUtc: '2026-12-23T13:00:00Z',
        ),
      );
  await env.db
      .into(env.db.bills)
      .insert(
        Bill(
          id: 'bill-empty',
          title: 'Unsettled',
          amountMinor: 200,
          dueDay: day,
          taskId: null,
          settled: false,
          settledAtUtc: null,
          createdAtUtc: '2026-12-23T13:00:00Z',
        ),
      );
  await env.db
      .into(env.db.wishes)
      .insert(
        Wish(
          id: 'wish-full',
          name: _oddText,
          priceMinor: 4000000,
          plan: 'time',
          targetMonth: '2026-12',
          monthlyMinor: null,
          note: _longText,
          createdAtUtc: '2026-12-23T13:00:00Z',
          doneDay: '2026-12-23',
          paidMinor: 3900000,
          expenseTransactionId: 'tx-wish',
        ),
      );
  await env.db
      .into(env.db.wishes)
      .insert(
        const Wish(
          id: 'wish-empty',
          name: 'Headphones',
          priceMinor: 1200000,
          plan: 'amount',
          targetMonth: null,
          monthlyMinor: 200000,
          note: '',
          createdAtUtc: '2026-12-23T13:00:00Z',
          doneDay: null,
          paidMinor: null,
          expenseTransactionId: null,
        ),
      );
  await env.db
      .into(env.db.wishEntries)
      .insert(
        const WishEntry(
          id: 'entry-wish',
          wishId: 'wish-full',
          amountMinor: 400000,
          month: '2026-12',
          day: '2026-12-23',
          madeAtUtc: '2026-12-23T13:00:00Z',
          start: false,
        ),
      );
  await env.db
      .into(env.db.wishEntries)
      .insert(
        const WishEntry(
          id: 'entry-correction',
          wishId: null,
          amountMinor: -10000,
          month: '2026-12',
          day: '2026-12-23',
          madeAtUtc: '2026-12-23T13:00:00Z',
          start: true,
        ),
      );
  await env.db
      .into(env.db.memoryFacts)
      .insert(
        MemoryFact(
          id: 'fact-nullables',
          content: 'Fact with links',
          topic: 'food',
          source: 'user',
          sourceDetail: '',
          chatMessageId: 'chat-link',
          createdAtUtc: '2026-12-23T13:00:00Z',
          updatedAtUtc: '2026-12-23T13:00:00Z',
          lastUsedAtUtc: '2026-12-23T13:00:00Z',
        ),
      );
  await env.db
      .into(env.db.memoryProposals)
      .insert(
        MemoryProposal(
          id: 'proposal-nullables',
          content: 'Proposal with links',
          topic: 'food',
          key: 'proposal with links',
          state: 'declined',
          sourceDetail: '',
          chatMessageId: 'chat-link',
          createdAtUtc: '2026-12-23T13:00:00Z',
          decidedAtUtc: '2026-12-23T13:00:00Z',
        ),
      );
  await env.db
      .into(env.db.memoryProposals)
      .insert(
        const MemoryProposal(
          id: 'proposal-empty',
          content: 'No links',
          topic: 'routine',
          key: 'no links',
          state: 'pending',
          sourceDetail: '',
          createdAtUtc: '2026-12-23T13:00:00Z',
        ),
      );
  await env.db
      .into(env.db.changeLogs)
      .insert(
        ChangeLog(
          id: 'log-nullables',
          seq: 99999,
          atUtc: '2026-12-23T13:00:00Z',
          day: day,
          zone: 'UTC',
          who: 'user',
          kind: 'task',
          summary: 'Nullable history',
          beforeState: null,
          afterState: null,
          visible: true,
          undone: false,
          undoOf: null,
        ),
      );
  await env.db
      .into(env.db.changeLogs)
      .insert(
        ChangeLog(
          id: 'log-set',
          seq: 100000,
          atUtc: '2026-12-23T13:00:00Z',
          day: day,
          zone: 'UTC',
          who: 'user',
          kind: 'task',
          summary: 'Set history',
          beforeState: '{}',
          afterState: '{}',
          visible: true,
          undone: true,
          undoOf: 'log-nullables',
        ),
      );
  await env.db
      .into(env.db.changeTargets)
      .insert(
        const ChangeTarget(changeId: 'log-nullables', target: 'task:nullable'),
      );
  await env.db
      .into(env.db.changeTargets)
      .insert(const ChangeTarget(changeId: 'log-set', target: 'task:set'));
  await env.db
      .into(env.db.habitEntries)
      .insert(
        HabitEntry(
          habitId: steps.id,
          day: '2026-12-22',
          value: 0,
          atUtc: '2026-12-23T13:00:00Z',
        ),
      );
  await env.db
      .into(env.db.habitEntries)
      .insert(
        HabitEntry(
          habitId: steps.id,
          day: '2026-12-21',
          value: 1,
          doneSteps: '0',
          atUtc: '2026-12-23T13:00:00Z',
        ),
      );
  await env.db
      .into(env.db.habitSteps)
      .insert(HabitStep(habitId: steps.id, position: 2, body: _oddText));
  await env.db
      .into(env.db.mealItems)
      .insert(
        MealItem(
          id: 'item-large',
          mealId: (await env.db.select(env.db.meals).get()).first.id,
          name: _longText,
          kcal: 1,
          proteinG: 1,
          carbsG: 2,
          fatG: 3,
          servings: 4,
        ),
      );
  await env.db
      .into(env.db.memoryFacts)
      .insert(
        const MemoryFact(
          id: 'fact-empty-link',
          content: 'Fact without links',
          topic: 'food',
          source: 'user',
          sourceDetail: '',
          createdAtUtc: '2026-12-23T13:00:00Z',
          updatedAtUtc: '2026-12-23T13:00:00Z',
        ),
      );
  await env.db
      .into(env.db.suggestions)
      .insert(
        Suggestion(
          id: 'decided-suggestion',
          kind: 'task',
          title: 'Decided',
          body: 'Done',
          state: 'accepted',
          day: day,
          payload: '{}',
          createdAtUtc: '2026-12-23T13:00:00Z',
          decidedAtUtc: '2026-12-23T13:00:00Z',
        ),
      );
  final external = await env.calendar.upsertEvent(
    title: 'External',
    day: day,
    startMinutes: 600,
    endMinutes: 630,
    allDay: false,
    timeZone: 'UTC',
    source: 'phone',
    externalId: 'event-1',
    reminderLeadMinutes: 5,
    location: const Value('Room 4'),
  );
  await env.calendar.setOwnLocation(external.id, 'Lab 2', everyOne: true);
  await env.calendar.upsertEvent(
    title: 'Aurora event',
    day: day,
    source: 'aurora',
  );
}

List<String> _canonicalRows(List<Map<String, dynamic>> rows) =>
    rows.map((row) => jsonEncode(row)).toList()..sort();

String _jsonFieldName(GeneratedColumn column) {
  if (column.$name == 'text') return 'content';
  return column.$name.replaceAllMapped(
    RegExp(r'_([a-z])'),
    (match) => match[1]!.toUpperCase(),
  );
}
