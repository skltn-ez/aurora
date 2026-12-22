import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
  });

  tearDown(() => env.close());

  group('calendar', () {
    test('upsert dedupes on source + external id', () async {
      final first = await env.calendar.upsertEvent(
        title: 'Dentist',
        day: '2025-12-23',
        startMinutes: 600,
        endMinutes: 660,
        timeZone: 'UTC',
        source: 'google',
        externalId: 'g-123',
      );
      final second = await env.calendar.upsertEvent(
        title: 'Dentist (moved)',
        day: '2025-12-24',
        startMinutes: 660,
        source: 'google',
        externalId: 'g-123',
      );
      expect(second.id, first.id);
      final events = await env.db.select(env.db.calendarEvents).get();
      expect(events, hasLength(1));
      expect(events.single.title, 'Dentist (moved)');
      expect(events.single.day, '2025-12-24');

      final coming = await env.calendar.watchComingUp(days: 3).first;
      expect(coming.single.isEvent, isTrue);
      expect(coming.single.title, 'Dentist (moved)');
      expect(coming.single.sourceAccount, 'google');
    });

    test('undo of an event upsert restores the previous title', () async {
      await env.calendar.upsertEvent(
        title: 'Standup',
        day: '2025-12-23',
        source: 'work',
        externalId: 'w-1',
      );
      await env.calendar.upsertEvent(
        title: 'Standup moved',
        day: '2025-12-23',
        source: 'work',
        externalId: 'w-1',
      );
      final history = await env.history.watchHistory(kind: 'calendar').first;
      // Two rows: add then edit. Undo the edit.
      expect(history, hasLength(2));
      final result = await env.history.undo(history.first.id);
      expect(result, isA<UndoApplied>());
      final event = (await env.db.select(env.db.calendarEvents).get()).single;
      expect(event.title, 'Standup');
    });
  });

  group('chat', () {
    test('messages keep order and structured payloads', () async {
      await env.chat.addMessage(who: 'me', body: 'hi');
      await env.chat.addMessage(
        who: 'aurora',
        kind: 'card',
        payload: const {'type': 'task', 'ref': 'abc'},
      );
      final msgs = await env.chat.watchRecent().first;
      expect(msgs, hasLength(2));
      expect(msgs.first.who, 'me');
      expect(msgs.last.who, 'aurora');
      final payload = jsonDecode(msgs.last.payload!) as Map;
      expect(payload['type'], 'task');
      expect(payload['ref'], 'abc');
    });
  });

  group('suggestions', () {
    test('open, decide and undo', () async {
      final s = await env.suggestions.create(
        kind: 'task',
        title: 'Move gym to 7am?',
        day: '2025-12-23',
      );
      var open = await env.suggestions.watchOpen().first;
      expect(open.single.id, s.id);

      await env.suggestions.decide(s.id, 'accepted');
      open = await env.suggestions.watchOpen().first;
      expect(open, isEmpty);
      final all = await env.suggestions.watchAll().first;
      expect(all.single.state, 'accepted');
      expect(all.single.decidedAtUtc, isNotNull);

      // Undo the decision: suggestion is open again.
      final result = await env.history.undoLatest();
      expect(result, isA<UndoApplied>());
      open = await env.suggestions.watchOpen().first;
      expect(open.single.state, 'open');
      expect(open.single.decidedAtUtc, isNull);
    });
  });

  group('settings', () {
    test('typed reads and writes with design defaults', () async {
      final all = await env.settings.all();
      expect(SettingsRepository.intOf(all, SettingKeys.kcalGoal), 2100);
      expect(SettingsRepository.intOf(all, SettingKeys.proteinGoalG), 120);
      expect(
        SettingsRepository.intOf(all, SettingKeys.defaultReminderMinutes),
        540,
      );
      expect(
        SettingsRepository.intOf(all, SettingKeys.reminderLeadMinutes),
        10,
      );
      expect(SettingsRepository.intOf(all, SettingKeys.snoozeMinutes), 10);
      expect(SettingsRepository.intOf(all, SettingKeys.quietFromMinutes), 1320);
      expect(SettingsRepository.intOf(all, SettingKeys.quietToMinutes), 420);
      expect(SettingsRepository.boolOf(all, SettingKeys.quietHours), isTrue);
      expect(SettingsRepository.stringOf(all, SettingKeys.currency), 'Rs');

      await env.settings.setInt(SettingKeys.kcalGoal, 2200);
      expect(await env.settings.getInt(SettingKeys.kcalGoal), 2200);
      await env.settings.setBool(SettingKeys.readAloud, true);
      expect(await env.settings.getBool(SettingKeys.readAloud), isTrue);
    });

    test('tracking off hides rows but undo still works', () async {
      await env.settings.setBool(SettingKeys.trackChanges, false);
      await env.tasks.createTask(title: 'Secret task', day: '2025-12-22');

      // Hidden from history...
      var history = await env.history.watchHistory().first;
      expect(history.where((h) => h.summary.contains('Secret task')), isEmpty);
      // ...but still in the table for session undo.
      final logs = await env.db.select(env.db.changeLogs).get();
      final hidden = logs.firstWhere((l) => l.summary.contains('Secret task'));
      expect(hidden.visible, isFalse);

      // undoLatest reaches the hidden row and removes the task.
      final result = await env.history.undoLatest();
      expect(result, isA<UndoApplied>());
      expect(
        await env.tasks.occurrencesBetween('2025-12-22', '2025-12-22'),
        isEmpty,
      );

      // Turn tracking back on; new changes are visible again.
      await env.settings.setBool(SettingKeys.trackChanges, true);
      await env.tasks.createTask(title: 'Visible task', day: '2025-12-22');
      history = await env.history.watchHistory().first;
      expect(history.first.summary, contains('Visible task'));
    });
  });

  group('history and analytics', () {
    test('filters by kind and who; analytics counts', () async {
      await env.tasks.createTask(title: 'Task one', day: '2025-12-22');
      await env.calendar.upsertEvent(
        title: 'Sync event',
        day: '2025-12-22',
        source: 'google',
        externalId: 'x',
      ); // who = 'aurora' by default

      final tasksOnly = await env.history.watchHistory(kind: 'task').first;
      expect(tasksOnly, hasLength(1));
      expect(tasksOnly.single.summary, 'Added Task one');

      final aurora = await env.history.watchHistory(who: 'aurora').first;
      expect(aurora, hasLength(1));
      expect(aurora.single.kind, 'calendar');

      final analytics = await env.history.watchAnalytics().first;
      expect(analytics.total, 2);
      expect(analytics.byAurora, 1);
      expect(analytics.byKind['task'], 1);
      expect(analytics.byKind['calendar'], 1);
      expect(analytics.daily, hasLength(7));
      expect(analytics.daily.last, 2);
    });

    test('double undo is a safe no-op; unknown id is typed', () async {
      await env.tasks.createTask(title: 'Once', day: '2025-12-22');
      final history = await env.history.watchHistory().first;
      final id = history.single.id;

      expect(await env.history.undo(id), isA<UndoApplied>());
      expect(await env.history.undo(id), isA<UndoAlreadyDone>());
      expect(await env.history.undo('no-such-id'), isA<UndoNotFound>());
    });

    test('undo refuses when a later change touched the same entity', () async {
      final task = await env.tasks.createTask(
        title: 'First',
        day: '2025-12-22',
      );
      var history = await env.history.watchHistory().first;
      final createId = history.firstWhere((h) => h.summary == 'Added First').id;

      await env.tasks.updateTask(task.copyWith(title: 'Second'));
      history = await env.history.watchHistory().first;
      final editId = history.first.id;

      // Undoing the creation now would destroy the rename: refused.
      final conflict = await env.history.undo(createId);
      expect(conflict, isA<UndoConflict>());

      // Undo the rename first, then the creation applies cleanly.
      expect(await env.history.undo(editId), isA<UndoApplied>());
      expect(await env.history.undo(createId), isA<UndoApplied>());
      expect(
        await env.tasks.occurrencesBetween('2025-12-22', '2025-12-22'),
        isEmpty,
      );
    });
  });

  group('export and delete', () {
    test('export is versioned JSON with all tables; delete reseeds', () async {
      await env.tasks.createTask(title: 'Export me', day: '2025-12-22');
      await env.food.createMeal(
        day: '2025-12-22',
        items: const [MealItemDraft(name: 'Rice', kcal: 400)],
      );
      await env.money.addTransaction(
        day: '2025-12-22',
        kind: 'expense',
        amountMinor: 1000,
      );

      final json = jsonDecode(await env.export.exportJson()) as Map;
      expect(json['app'], 'aurora');
      expect(json['version'], ExportService.version);
      final data = json['data'] as Map;
      expect((data['tasks'] as List), hasLength(1));
      expect((data['meals'] as List), hasLength(1));
      expect((data['mealItems'] as List), hasLength(1));
      expect((data['transactions'] as List), hasLength(1));
      expect((data['settings'] as List), hasLength(defaultSettings.length));
      // No API keys anywhere: the database has no such table.
      expect(data.containsKey('apiKeys'), isFalse);
      expect(data.containsKey('secrets'), isFalse);

      await env.db.deleteEverything();
      final counts = await tableCounts(env.db);
      for (final entry in counts.entries) {
        if (entry.key == 'settings') {
          expect(entry.value, defaultSettings.length);
        } else if (entry.key == 'categories') {
          expect(entry.value, defaultCategories.length);
        } else {
          expect(entry.value, 0, reason: '${entry.key} should be empty');
        }
      }
    });
  });
}
