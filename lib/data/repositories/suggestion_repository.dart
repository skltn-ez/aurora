/// Suggestions Aurora makes (move the gym, plan mornings, weekend meals).
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../ids.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';

class SuggestionRepository {
  SuggestionRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  /// Create a suggestion. [kind] should be one of the change-log kinds
  /// ('task', 'habit', 'food', 'money', 'calendar', 'settings') so the history
  /// sentence lands in the right Analytics group.
  Future<Suggestion> create({
    required String kind,
    required String title,
    String body = '',
    String? day,
    Map<String, Object?>? payload,
    String who = 'aurora',
  }) => db.transaction(() async {
    final id = newId();
    await db
        .into(db.suggestions)
        .insert(
          Suggestion(
            id: id,
            kind: kind,
            title: title,
            body: body,
            state: 'open',
            day: day,
            payload: payload == null ? null : jsonEncode(payload),
            createdAtUtc: ctx.clock().toUtc().toIso8601String(),
          ),
        );
    final after = {'suggestion:$id': await _snap.suggestion(id)};
    await _recorder.record(
      who: who,
      kind: kind,
      summary: 'Suggested: $title',
      before: const {},
      after: after,
    );
    return (await (db.select(
      db.suggestions,
    )..where((s) => s.id.equals(id))).getSingle());
  });

  /// Open suggestions, oldest first.
  Stream<List<Suggestion>> watchOpen() => watchTables(
    db,
    [db.suggestions],
    () =>
        (db.select(db.suggestions)
              ..where((s) => s.state.equals('open'))
              ..orderBy([(s) => OrderingTerm.asc(s.createdAtUtc)]))
            .get(),
  );

  Stream<List<Suggestion>> watchAll() => watchTables(
    db,
    [db.suggestions],
    () => (db.select(
      db.suggestions,
    )..orderBy([(s) => OrderingTerm.desc(s.createdAtUtc)])).get(),
  );

  /// Close an open suggestion whose reason no longer holds. Writes no
  /// change-log row, so it is not history, and it is not a decline: the same
  /// suggestion may come back when its reason does. A no-op unless open.
  Future<void> expire(String id) =>
      (db.update(
        db.suggestions,
      )..where((s) => s.id.equals(id) & s.state.equals('open'))).write(
        SuggestionsCompanion(
          state: const Value('expired'),
          decidedAtUtc: Value(ctx.clock().toUtc().toIso8601String()),
        ),
      );

  /// Accept or dismiss a suggestion.
  Future<void> decide(String id, String state, {String who = 'user'}) =>
      db.transaction(() async {
        final s = await (db.select(
          db.suggestions,
        )..where((x) => x.id.equals(id))).getSingleOrNull();
        if (s == null || s.state != 'open') return;
        final before = {'suggestion:$id': await _snap.suggestion(id)};
        await (db.update(db.suggestions)..where((x) => x.id.equals(id))).write(
          s
              .copyWith(
                state: state,
                decidedAtUtc: Value<String?>(
                  ctx.clock().toUtc().toIso8601String(),
                ),
              )
              .toCompanion(false),
        );
        final after = {'suggestion:$id': await _snap.suggestion(id)};
        await _recorder.record(
          who: who,
          kind: s.kind,
          summary: state == 'accepted'
              ? 'Accepted: ${s.title}'
              : 'Dismissed: ${s.title}',
          before: before,
          after: after,
        );
      });
}
