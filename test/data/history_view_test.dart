import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;
  setUp(() => env = Env());
  tearDown(() => env.close());

  Future<List<ChangeEntry>> history() => env.history.watchHistory().first;
  Future<List<String>> lines() async => [
    for (final e in await history()) e.summary,
  ];
  Future<int?> limit(String id) async =>
      (await env.money.categoryById(id))!.monthlyLimitMinor;
  Future<void> setLimit(String id, int rupees) async {
    final Category c = (await env.money.categoryById(id))!;
    await env.money.updateCategory(
      c.copyWith(monthlyLimitMinor: Value(rupees * 100)),
    );
    env.clock.advance(const Duration(seconds: 1));
  }

  /// A row as 0.1.20 wrote it.
  Future<void> oldRow(
    String key,
    String type,
    String? before,
    String after,
  ) async {
    Map<String, Object?>? snap(String? v) => v == null
        ? null
        : {
            'data': {'key': key, 'type': type, 'value': v},
          };
    await env.db.transaction(
      () => ChangeRecorder(env.db, env.ctx).record(
        who: 'user',
        kind: 'settings',
        summary: '$key changed to $after',
        before: {'setting:$key': snap(before)},
        after: {'setting:$key': snap(after)},
      ),
    );
  }

  test(
    'stepping a limit is one entry and one Undo goes all the way back',
    () async {
      final int? start = await limit('fun');
      for (final int r in [4500, 4000, 3500, 500, 500, 500, 1000]) {
        await setLimit('fun', r);
      }
      expect(await lines(), ['Fun limit changed to Rs 1,000']);
      final ChangeEntry entry = (await history()).single;
      expect(entry.earlierIds, hasLength(4));
      expect((await env.history.watchAnalytics().first).total, 1);

      expect(await env.history.undoEntry(entry), isA<UndoApplied>());
      expect(await limit('fun'), start);
      final List<ChangeEntry> after = await history();
      expect(
        [for (final e in after) e.summary],
        [
          'Undid: Fun limit changed to Rs 1,000',
          'Fun limit changed to Rs 1,000',
        ],
      );
      expect(after.last.undone, isTrue);
      expect(await env.history.undoEntry(entry), isA<UndoAlreadyDone>());
    },
  );

  test('Undo of a run refuses when the limit moved again later', () async {
    await setLimit('fun', 4500);
    await setLimit('fun', 4200);
    final ChangeEntry entry = (await history()).single;
    env.clock.advance(const Duration(hours: 1));
    await setLimit('fun', 900);
    expect(await env.history.undoEntry(entry), isA<UndoConflict>());
    expect(await limit('fun'), 90000);
    expect(await history(), hasLength(2));
  });

  test('the toast Undo still takes back only the last tap', () async {
    await setLimit('fun', 4500);
    final UndoableAction last = await env.history.runUndoable(
      () => setLimit('fun', 4200),
    );
    expect(await env.history.undoAction(last), isA<UndoApplied>());
    expect(await limit('fun'), 450000);
    final ChangeEntry first = (await history()).last;
    expect(first.summary, 'Fun limit changed to Rs 4,500');
    expect(first.undone, isFalse);
    expect(await env.history.undoEntry(first), isA<UndoApplied>());
  });

  test('other categories, later changes and renames stay apart', () async {
    await setLimit('fun', 4500);
    await setLimit('bills', 4500);
    await setLimit('fun', 4000);
    env.clock.advance(const Duration(minutes: 10));
    await setLimit('fun', 3500);
    final Category c = (await env.money.categoryById('fun'))!;
    await env.money.updateCategory(c.copyWith(name: 'Play'));
    expect(await lines(), [
      'Fun renamed to Play',
      'Fun limit changed to Rs 3,500',
      'Fun limit changed to Rs 4,000',
      'Bills limit changed to Rs 4,500',
      'Fun limit changed to Rs 4,500',
    ]);
  });

  test('going there and back leaves nothing', () async {
    final int start = (await limit('fun'))! ~/ 100;
    await setLimit('fun', start + 500);
    await setLimit('fun', start);
    expect(await history(), isEmpty);
    expect((await env.history.watchAnalytics().first).total, 0);
  });

  test('every tracking switch stays on record', () async {
    await env.settings.setBool(SettingKeys.trackChanges, false);
    await env.settings.setBool(SettingKeys.trackChanges, true);
    expect(await history(), hasLength(2));
  });

  test('rows saved by 0.1.20 read cleanly', () async {
    await oldRow('calendarConnected', 'string', null, 'google');
    await oldRow('calendarSelection', 'string', null, '["5"]');
    await oldRow('calendarSyncWay', 'string', null, 'both');
    await oldRow('calendarHome', 'string', '', '5');
    await oldRow('calendarLastSync', 'string', null, '2026-12-29T02:25:01Z');
    await oldRow('calendarSyncFailed', 'string', null, 'false');
    await oldRow('calendarSyncFailed', 'string', 'false', 'false');
    await oldRow('theme', 'string', 'auto', 'light');
    await oldRow('quietFromMinutes', 'int', '1320', '1350');
    await oldRow('somethingNew', 'string', null, '{"a":1}');
    expect(await lines(), [
      'A setting changed',
      'Quiet hours start changed to 10:30 pm',
      'Theme changed to Light',
      'Calendar for tasks changed',
      'Calendar sync changed to Both ways',
      'Calendars shown in Aurora changed',
      'Calendars connected: Google',
    ]);
  });

  test(
    'new internal notes are hidden, and a calendar shows its name',
    () async {
      await env.settings.setString('calendarLastSync', '2026-12-29T02:25:01Z');
      await env.settings.setString(
        SettingKeys.calendarHome,
        '5',
        valueName: 'Personal',
      );
      expect(await lines(), ['Calendar for tasks changed to Personal']);
      final Iterable<ChangeLog> notes =
          (await env.db.select(env.db.changeLogs).get()).where(
            (c) => !c.visible,
          );
      expect(notes, hasLength(1));
      final ChangeEntry e = (await history()).single;
      expect(await env.history.undoEntry(e), isA<UndoApplied>());
      expect(
        (await lines()).first,
        'Undid: Calendar for tasks changed to Personal',
      );
    },
  );
}
