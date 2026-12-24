import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Everything in `Env`, plus the restore service under test.
class _World {
  _World() : env = Env(now: DateTime.utc(2026, 6, 15, 9));

  final Env env;
  AuroraDatabase get db => env.db;
  late final RestoreService restore = RestoreService(db);

  Future<void> close() => env.close();
}

/// A database holding at least one row in every table.
///
/// Only the restore helper needs this shape; it is the fixture the brief asks
/// for and is never shipped.
Future<void> _seedEverything(Env env) async {
  final today = env.ctx.today();

  // Groups and a task in a group, finished as a repeating occurrence so a
  // taskCompletions row exists too.
  final group = await env.groups.createGroup(
    name: 'Study',
    color: kGroupColors.first.$2,
  );
  final repeating = await env.tasks.createTask(
    title: 'Review notes',
    day: today,
    groupId: group.id,
    repeat: 'week',
    timeMinutes: 540,
    reminderLeadMinutes: 10,
  );
  await env.tasks.setDone(repeating.id, today, true);
  await env.tasks.createTask(title: 'Read a chapter', day: today);
  // A second change so the log has more than one row and target.
  await env.tasks.createTask(title: 'Plan the week', day: addDays(today, 1));

  // A routine habit with steps and a recorded entry.
  final habit = await env.habits.createHabit(
    name: 'Morning routine',
    kind: 'steps',
    steps: const ['Stretch', 'Shower', 'Breakfast'],
  );
  await env.habits.setEntry(
    habitId: habit.id,
    day: today,
    value: 2,
    doneSteps: const {0, 1},
  );

  // A meal with two items.
  await env.food.createMeal(
    day: today,
    mealType: 'Lunch',
    note: 'Leftovers',
    items: const [
      MealItemDraft(name: 'Rice', kcal: 200, proteinG: 4.5, servings: 1.5),
      MealItemDraft(name: 'Dal', kcal: 150, carbsG: 20),
    ],
  );

  // Money: a transaction, and a bill linked to the task that pays it.
  final billTask = await env.tasks.createTask(title: 'Pay rent', day: today);
  await env.money.addBill(
    title: 'Rent',
    amountMinor: 1000000,
    dueDay: addDays(today, 5),
    taskId: billTask.id,
  );
  await env.money.addTransaction(
    day: today,
    kind: 'expense',
    amountMinor: 4500,
    categoryId: 'groceries',
    note: 'Milk',
  );
  await env.money.addTransaction(
    day: today,
    kind: 'income',
    amountMinor: 250000,
    categoryId: 'salary',
    note: 'Salary',
  );

  // A deleted built-in category: the copy must remember it stays gone.
  await env.money.deleteCategory('fun');

  // Calendar, chat, a suggestion, memory fact and a pending proposal.
  await env.calendar.upsertEvent(
    title: 'Dentist',
    day: today,
    startMinutes: 600,
    endMinutes: 660,
    source: 'phone',
  );
  final message = await env.chat.addMessage(
    who: 'me',
    body: 'Remember the keys',
  );
  await env.chat.addMessage(who: 'aurora', body: 'Noted.');
  await env.suggestions.create(
    kind: 'task',
    title: 'Move gym to the evening',
    day: today,
  );
  await env.memory.add(
    text: 'Prefers short answers',
    topic: MemoryTopics.talk,
    chatMessageId: message.id,
  );
  await env.memory.propose(text: 'Drinks tea in the afternoon', topic: 'food');
  await env.wishes.addWish(
    name: 'New phone',
    priceMinor: 4000000,
    plan: 'time',
    targetMonth: '2026-12',
    savedAlreadyMinor: 500000,
  );
  final wish = (await env.wishes.wishes()).single;
  await env.wishes.setAside(wish.id, 400000);

  // A changed setting.
  await env.settings.setString(SettingKeys.userName, 'Sam');
}

/// The `data` object of an export, for comparing two copies.
Map<String, Object?> _dataOf(String json) =>
    jsonDecode(json)['data'] as Map<String, Object?>;

/// An export with one table's rows replaced (or removed when [rows] is null).
String _withTable(String json, String table, Object? rows) {
  final doc = jsonDecode(json) as Map<String, Object?>;
  final data = Map<String, Object?>.from(doc['data'] as Map);
  if (rows == null) {
    data.remove(table);
  } else {
    data[table] = rows;
  }
  doc['data'] = data;
  return jsonEncode(doc);
}

/// An export with [table] present but set to JSON null.
String _withNullTable(String json, String table) {
  final doc = jsonDecode(json) as Map<String, Object?>;
  final data = Map<String, Object?>.from(doc['data'] as Map);
  data[table] = null;
  doc['data'] = data;
  return jsonEncode(doc);
}

/// Copies [data] with every table's rows sorted by their JSON text, so two
/// copies compare equal regardless of the order the rows came back in.
Map<String, Object?> _sortedData(Map<String, Object?> data) => {
  for (final entry in data.entries)
    entry.key: entry.value is List
        ? _sortedRows((entry.value as List).cast<Object?>())
        : entry.value,
};

List<Object?> _sortedRows(List<Object?> rows) {
  final sorted = <Object?>[...rows];
  sorted.sort((a, b) => jsonEncode(a).compareTo(jsonEncode(b)));
  return sorted;
}

/// Every table's rows as JSON, shaped like an export's `data`, sorted by row
/// JSON text. Used to prove a refused or failed restore changed nothing.
Future<Map<String, Object?>> _snapshot(AuroraDatabase db) async {
  final data = <String, Object?>{
    'settings': [
      for (final row in await db.select(db.settings).get()) row.toJson(),
    ],
    'categories': [
      for (final row in await db.select(db.categories).get()) row.toJson(),
    ],
    'taskGroups': [
      for (final row in await db.select(db.taskGroups).get()) row.toJson(),
    ],
    'tasks': [for (final row in await db.select(db.tasks).get()) row.toJson()],
    'taskCompletions': [
      for (final row in await db.select(db.taskCompletions).get()) row.toJson(),
    ],
    'habits': [
      for (final row in await db.select(db.habits).get()) row.toJson(),
    ],
    'habitSteps': [
      for (final row in await db.select(db.habitSteps).get()) row.toJson(),
    ],
    'habitEntries': [
      for (final row in await db.select(db.habitEntries).get()) row.toJson(),
    ],
    'meals': [for (final row in await db.select(db.meals).get()) row.toJson()],
    'mealItems': [
      for (final row in await db.select(db.mealItems).get()) row.toJson(),
    ],
    'transactions': [
      for (final row in await db.select(db.transactions).get()) row.toJson(),
    ],
    'bills': [for (final row in await db.select(db.bills).get()) row.toJson()],
    'calendarEvents': [
      for (final row in await db.select(db.calendarEvents).get()) row.toJson(),
    ],
    'chatMessages': [
      for (final row in await db.select(db.chatMessages).get()) row.toJson(),
    ],
    'suggestions': [
      for (final row in await db.select(db.suggestions).get()) row.toJson(),
    ],
    'memoryFacts': [
      for (final row in await db.select(db.memoryFacts).get()) row.toJson(),
    ],
    'memoryProposals': [
      for (final row in await db.select(db.memoryProposals).get()) row.toJson(),
    ],
    'wishes': [
      for (final row in await db.select(db.wishes).get()) row.toJson(),
    ],
    'wishEntries': [
      for (final row in await db.select(db.wishEntries).get()) row.toJson(),
    ],
    'changeLog': [
      for (final row in await db.select(db.changeLogs).get()) row.toJson(),
    ],
    'changeTargets': [
      for (final row in await db.select(db.changeTargets).get()) row.toJson(),
    ],
  };
  return _sortedData(data);
}

/// Task rows compared by their full content, not by query order.
Future<List<Object?>> _taskRows(AuroraDatabase db) async => _sortedRows([
  for (final row in await db.select(db.tasks).get()) row.toJson(),
]);

void main() {
  late _World first;

  setUp(() => first = _World());

  tearDown(() => first.close());

  test('a full copy restores into a second database, minus events', () async {
    await _seedEverything(first.env);
    final copy = await first.env.export.exportJson();

    final second = _World();
    addTearDown(second.close);
    await second.restore.restore(copy);

    final again = await second.env.export.exportJson();
    final expected = Map<String, Object?>.from(_dataOf(copy))
      ..['calendarEvents'] = const <Object?>[];
    expect(_sortedData(_dataOf(again)), _sortedData(expected));

    // The calendar is cleared, not restored: the phone holds the truth.
    expect(await second.db.select(second.db.calendarEvents).get(), isEmpty);

    // Fields the brief names are byte-identical, not merely counted.
    expect(await _taskRows(second.db), await _taskRows(first.db));
    expect(
      _sortedRows([
        for (final row in await second.db.select(second.db.habitSteps).get())
          row.toJson(),
      ]),
      _sortedRows([
        for (final row in await first.db.select(first.db.habitSteps).get())
          row.toJson(),
      ]),
    );
    // The deleted category is still deleted.
    expect(await second.env.money.categoryById('fun'), isNull);
    expect(await second.env.settings.getString(SettingKeys.userName), 'Sam');
  });

  test('restoring over existing rows replaces them', () async {
    await _seedEverything(first.env);
    final copy = await first.env.export.exportJson();

    // Add rows the copy does not know about.
    await first.env.tasks.createTask(title: 'Written later', day: '2026-07-01');
    await first.env.food.createMeal(
      day: '2026-07-01',
      items: const [MealItemDraft(name: 'Toast', kcal: 90)],
    );
    final before = await tableCounts(first.db);

    await first.restore.restore(copy);
    final after = await tableCounts(first.db);

    expect(after['tasks'], before['tasks']! - 1);
    expect(after['meals'], before['meals']! - 1);
    final titles = (await first.db.select(first.db.tasks).get()).map(
      (t) => t.title,
    );
    expect(titles, isNot(contains('Written later')));
    expect(
      await first.db.select(first.db.calendarEvents).get(),
      isEmpty,
      reason: 'the phone calendar is read again, never restored',
    );
    final expected = Map<String, Object?>.from(_dataOf(copy))
      ..['calendarEvents'] = const <Object?>[];
    expect(await _snapshot(first.db), _sortedData(expected));
  });

  test('a damaged row, the wrong app, a newer version and non-JSON are '
      'refused and change nothing', () async {
    await _seedEverything(first.env);
    final copy = await first.env.export.exportJson();
    final before = await _snapshot(first.db);
    final tasksBefore = await _taskRows(first.db);

    // One task without its id: the generated fromJson cannot read it.
    final brokenRows = [
      for (final row in (_dataOf(copy)['tasks'] as List))
        Map<String, Object?>.from(row as Map)..remove('id'),
    ];
    final damaged = _withTable(copy, 'tasks', brokenRows);

    // A row that is not an object at all.
    final wrongShape = _withTable(copy, 'meals', [42]);

    // A table that is present but not a list.
    final notAList = _withTable(copy, 'habits', {'not': 'a list'});

    // A table whose value is null, rather than an older copy omitting it.
    final wrongTable = _withNullTable(copy, 'tasks');

    final newer = jsonEncode({
      ...jsonDecode(copy) as Map<String, Object?>,
      'version': ExportService.version + 1,
    });
    final otherApp = jsonEncode({
      ...jsonDecode(copy) as Map<String, Object?>,
      'app': 'something else',
    });

    Future<RestoreProblem> problemOf(String json) async {
      try {
        await first.restore.restore(json);
      } on RestoreException catch (e) {
        return e.problem;
      }
      fail('expected a RestoreException');
    }

    expect(await problemOf(damaged), RestoreProblem.damaged);
    expect(await problemOf(wrongShape), RestoreProblem.damaged);
    expect(await problemOf(wrongTable), RestoreProblem.damaged);
    expect(await problemOf(notAList), RestoreProblem.damaged);
    expect(await problemOf(newer), RestoreProblem.newerVersion);
    expect(await problemOf(otherApp), RestoreProblem.notAurora);
    expect(await problemOf('not json at all'), RestoreProblem.notAurora);
    expect(await problemOf('[]'), RestoreProblem.notAurora);
    expect(await problemOf('{}'), RestoreProblem.notAurora);

    expect(await _snapshot(first.db), before);
    expect(await _taskRows(first.db), tasksBefore);
  });

  test('a write that fails midway rolls back and counts as damaged', () async {
    await _seedEverything(first.env);
    final copy = await first.env.export.exportJson();
    final before = await _snapshot(first.db);
    final tasksBefore = await _taskRows(first.db);

    // The same task id twice: both rows parse, so the failure happens inside
    // the transaction, after the old rows were already deleted.
    final tasks = [
      for (final row in (_dataOf(copy)['tasks'] as List))
        Map<String, Object?>.from(row as Map),
    ];
    final duplicate = _withTable(copy, 'tasks', [...tasks, tasks.first]);

    await expectLater(
      first.restore.restore(duplicate),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.problem,
          'problem',
          RestoreProblem.damaged,
        ),
      ),
    );

    expect(await _snapshot(first.db), before);
    expect(await _taskRows(first.db), tasksBefore);
    expect(tasksBefore, isNotEmpty);
  });

  test('a copy without taskGroups still restores', () async {
    await _seedEverything(first.env);
    final copy = await first.env.export.exportJson();
    final withoutGroups = _withTable(copy, 'taskGroups', null);
    final data = _dataOf(withoutGroups);
    expect(data.containsKey('taskGroups'), isFalse);

    final second = _World();
    addTearDown(second.close);
    await second.restore.restore(withoutGroups);

    expect(await second.db.select(second.db.taskGroups).get(), isEmpty);
    // Tasks survive; their group id is kept as plain text, not a foreign key.
    final tasks = await second.db.select(second.db.tasks).get();
    expect(tasks.map((t) => t.title), contains('Read a chapter'));
    expect(
      tasks.where((t) => t.groupId != null).map((t) => t.groupId).toSet(),
      isNotEmpty,
    );
  });

  test('preview counts the copy and writes nothing', () async {
    await _seedEverything(first.env);
    final copy = await first.env.export.exportJson();

    final second = _World();
    addTearDown(second.close);
    final before = await _snapshot(second.db);

    final preview = second.restore.preview(copy);

    expect(preview.tasks, greaterThan(0));
    expect(preview.habits, 1);
    expect(preview.meals, 1);
    expect(preview.transactions, 2);
    expect(preview.exportedAtUtc, DateTime.utc(2026, 6, 15, 9));
    // preview is pure: the database is untouched.
    expect(await _snapshot(second.db), before);
    expect(await second.db.select(second.db.tasks).get(), isEmpty);

    // A copy with no tasks counts zero rather than throwing.
    final emptyTasks = _withTable(copy, 'tasks', const []);
    expect(second.restore.preview(emptyTasks).tasks, 0);
  });

  test('preview refuses a bad copy with the same problems as restore', () {
    expect(
      () => first.restore.preview('nope'),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.problem,
          'problem',
          RestoreProblem.notAurora,
        ),
      ),
    );
    expect(
      () => first.restore.preview(
        jsonEncode({
          'app': 'aurora',
          'version': 999,
          'data': <String, Object?>{},
        }),
      ),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.problem,
          'problem',
          RestoreProblem.newerVersion,
        ),
      ),
    );
    expect(
      () => first.restore.preview(
        jsonEncode({'app': 'aurora', 'version': 1, 'data': 'no'}),
      ),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.problem,
          'problem',
          RestoreProblem.damaged,
        ),
      ),
    );
  });

  test(
    'a copy missing settings and categories leaves the phone rows',
    () async {
      await _seedEverything(first.env);
      final copy = await first.env.export.exportJson();
      final withoutThose = _withTable(
        _withTable(copy, 'settings', null),
        'categories',
        null,
      );

      final second = _World();
      addTearDown(second.close);
      final settingsBefore = await second.db.select(second.db.settings).get();
      final categoriesBefore = await second.db
          .select(second.db.categories)
          .get();
      expect(settingsBefore, isNotEmpty, reason: 'defaults are seeded');
      expect(categoriesBefore, isNotEmpty, reason: 'defaults are seeded');

      await second.restore.restore(withoutThose);

      expect(await second.db.select(second.db.settings).get(), settingsBefore);
      expect(
        await second.db.select(second.db.categories).get(),
        categoriesBefore,
      );
      // Other tables were still replaced from the copy.
      expect(
        (await second.db.select(second.db.tasks).get()).map((t) => t.title),
        contains('Read a chapter'),
      );
    },
  );

  test(
    'restored history keeps seq order and undo links, and undo works',
    () async {
      await _seedEverything(first.env);
      await first.env.tasks.createTask(
        title: 'Temporary note',
        day: '2026-06-16',
      );
      expect(await first.env.history.undoLatest(), isA<UndoApplied>());
      await first.env.tasks.createTask(
        title: 'Newest change',
        day: '2026-06-17',
      );
      final copy = await first.env.export.exportJson();

      final historyBefore = await first.env.history.watchHistory().first;
      final seqsBefore = historyBefore.map((e) => e.seq).toList();
      expect(seqsBefore, [...seqsBefore]..sort((a, b) => b.compareTo(a)));
      expect(seqsBefore.toSet().length, seqsBefore.length);
      final linksBefore = {
        for (final entry in historyBefore) entry.id: entry.undoOf,
      };
      final undoEntry = historyBefore.firstWhere((e) => e.undoOf != null);
      expect(historyBefore.map((e) => e.id), contains(undoEntry.undoOf));

      final second = _World();
      addTearDown(second.close);
      await second.restore.restore(copy);

      final historyAfter = await second.env.history.watchHistory().first;
      expect(
        historyAfter.map((e) => e.id).toList(),
        historyBefore.map((e) => e.id).toList(),
      );
      expect(historyAfter.map((e) => e.seq).toList(), seqsBefore);
      final linksAfter = {
        for (final entry in historyAfter) entry.id: entry.undoOf,
      };
      expect(linksAfter, linksBefore);
      expect(
        historyAfter.firstWhere((e) => e.id == undoEntry.id).undoOf,
        undoEntry.undoOf,
      );

      // Undo the newest restored change.
      final newest = historyAfter.first;
      expect(newest.summary, contains('Newest change'));
      expect(await second.env.history.undo(newest.id), isA<UndoApplied>());
      final titles = (await second.db.select(second.db.tasks).get()).map(
        (t) => t.title,
      );
      expect(titles, isNot(contains('Newest change')));
      expect(titles, isNot(contains('Temporary note')));
    },
  );

  test('restoring removes the phone data change history', () async {
    await _seedEverything(first.env);
    final copy = await first.env.export.exportJson();

    final second = _World();
    addTearDown(second.close);
    final phoneTask = await second.env.tasks.createTask(
      title: 'Phone only task',
      day: '2026-06-20',
    );
    final phoneLogs = await second.db.select(second.db.changeLogs).get();
    final phoneLogIds = phoneLogs.map((l) => l.id).toSet();
    expect(phoneLogIds, isNotEmpty);
    final phoneTargets = await second.db.select(second.db.changeTargets).get();
    expect(
      phoneTargets.where((t) => phoneLogIds.contains(t.changeId)),
      isNotEmpty,
    );

    await second.restore.restore(copy);

    final logsAfter = await second.db.select(second.db.changeLogs).get();
    final targetsAfter = await second.db.select(second.db.changeTargets).get();
    expect(
      logsAfter.map((l) => l.id).toSet().intersection(phoneLogIds),
      isEmpty,
    );
    expect(
      targetsAfter.where((t) => phoneLogIds.contains(t.changeId)),
      isEmpty,
    );
    expect(
      (await second.db.select(second.db.tasks).get()).map((t) => t.id),
      isNot(contains(phoneTask.id)),
    );
    final copyLogIds = {
      for (final row in _dataOf(copy)['changeLog'] as List)
        (row as Map)['id'] as String,
    };
    expect(logsAfter.map((l) => l.id).toSet(), copyLogIds);
  });
}
