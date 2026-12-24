// A phone full of data on version 3 moves to version 4: every row and every
// column stays as it was, and a habit change made before the upgrade can
// still be undone afterwards.
import 'dart:convert';
import 'dart:io';

import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const List<String> _new = <String>['note', 'atMost', 'gapNudge'];

/// A change-log state as version 3 wrote it, without the new habit columns.
String? _asVersion3(String? raw) {
  if (raw == null) return null;
  final Map<String, Object?> state = (jsonDecode(raw) as Map)
      .cast<String, Object?>();
  for (final MapEntry<String, Object?> e in state.entries) {
    if (!e.key.startsWith('habit:') || e.value is! Map) continue;
    final Map<Object?, Object?> data =
        (e.value! as Map<Object?, Object?>)['data']! as Map<Object?, Object?>;
    _new.forEach(data.remove);
  }
  return jsonEncode(state);
}

Future<Map<String, List<Map<String, Object?>>>> _everything(
  AuroraDatabase db,
) async {
  final Map<String, List<Map<String, Object?>>> out =
      <String, List<Map<String, Object?>>>{};
  for (final TableInfo<Table, Object?> t in db.allTables) {
    final List<QueryRow> rows = await db
        .customSelect('SELECT * FROM "${t.actualTableName}" ORDER BY rowid')
        .get();
    out[t.actualTableName] = <Map<String, Object?>>[
      for (final QueryRow r in rows)
        Map<String, Object?>.of(r.data)..removeWhere(
          (String k, _) =>
              t.actualTableName == 'habits' &&
              <String>{'note', 'at_most', 'gap_nudge'}.contains(k),
        ),
    ];
  }
  return out;
}

void main() {
  test('a full version 3 phone keeps everything and can still undo', () async {
    final Directory dir = Directory.systemTemp.createTempSync('aurora_up');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/aurora.sqlite');
    DateTime now = DateTime.utc(2026, 12, 24, 9);
    final AppClock ctx = AppClock(clock: () => now);

    final AuroraDatabase old = AuroraDatabase(NativeDatabase(file));
    await SampleData(old, ctx).add();
    final HabitRepository habits = HabitRepository(old, ctx);
    final Habit water = await habits.createHabit(
      name: 'Water',
      kind: 'count',
      goal: 8,
      unit: 'glasses',
      reminderMinutes: 480,
      reminderEveryMinutes: 60,
      reminderUntilMinutes: 1320,
    );
    now = now.add(const Duration(minutes: 5));
    await habits.adjustCount(water.id, '2026-12-24', 1);
    final Habit gone = await habits.createHabit(name: 'Stretch', kind: 'check');
    now = now.add(const Duration(minutes: 5));
    await habits.deleteHabit(gone.id);

    for (final ChangeLog c in await old.select(old.changeLogs).get()) {
      await (old.update(old.changeLogs)..where((t) => t.id.equals(c.id))).write(
        ChangeLogsCompanion(
          beforeState: Value<String?>(_asVersion3(c.beforeState)),
          afterState: Value<String?>(_asVersion3(c.afterState)),
        ),
      );
    }
    final Map<String, List<Map<String, Object?>>> before = await _everything(
      old,
    );
    for (final String column in <String>['note', 'at_most', 'gap_nudge']) {
      await old.customStatement('ALTER TABLE habits DROP COLUMN $column');
    }
    await old.customStatement('DROP TABLE wish_entries');
    await old.customStatement('DROP TABLE wishes');
    await old.customStatement('PRAGMA user_version = 3');
    await old.close();

    final AuroraDatabase db = AuroraDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(before['habits'], isNotEmpty);
    expect(await _everything(db), before);
    expect(
      (await db.customSelect('PRAGMA integrity_check').get())
          .single
          .data
          .values
          .single,
      'ok',
    );
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);

    // Newest first: the deleted habit comes back, then the logged glass goes.
    final HistoryRepository history = HistoryRepository(db, ctx);
    expect(await history.undoLatest(), isA<UndoApplied>());
    final Habit back = (await db.select(db.habits).get()).firstWhere(
      (Habit h) => h.id == gone.id,
    );
    expect(back.note, '');
    expect(back.gapNudge, isTrue);
    expect(await history.undoLatest(), isA<UndoApplied>());
    expect(await history.undoLatest(), isA<UndoApplied>());
    expect(
      await HabitRepository(db, ctx).entryOn(water.id, '2026-12-24'),
      isNull,
    );
  });
}
