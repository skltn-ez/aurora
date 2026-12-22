/// The Talk conversation: messages with structured card payloads.
///
/// Chat messages are conversation, not tracked changes, so they do not write
/// change-log rows.
library;

import 'dart:convert';

import '../aurora_database.dart';

import 'package:drift/drift.dart';

import '../ids.dart';
import '../time.dart';
import '../watch.dart';

class ChatRepository {
  ChatRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  /// Add a message. [who] is 'me', 'aurora', 'text' or 'card'; [payload] is the
  /// structured card data encoded as JSON. [seq] keeps insertion order even
  /// when messages share a timestamp.
  Future<ChatMessage> addMessage({
    required String who,
    String? body,
    String? kind,
    Map<String, Object?>? payload,
  }) => db.transaction(() async {
    final id = newId();
    final latest =
        await (db.select(db.chatMessages)
              ..orderBy([(m) => OrderingTerm.desc(m.seq)])
              ..limit(1))
            .getSingleOrNull();
    await db
        .into(db.chatMessages)
        .insert(
          ChatMessage(
            id: id,
            seq: (latest?.seq ?? 0) + 1,
            atUtc: ctx.clock().toUtc().toIso8601String(),
            who: who,
            body: body,
            kind: kind,
            payload: payload == null ? null : jsonEncode(payload),
          ),
        );
    return (await (db.select(
      db.chatMessages,
    )..where((m) => m.id.equals(id))).getSingle());
  });

  /// Recent messages, newest last, capped at [limit]. Ordered by the
  /// increasing [ChatMessages.seq] column, not the random id.
  Stream<List<ChatMessage>> watchRecent({int limit = 200}) =>
      watchTables(db, [db.chatMessages], () async {
        final all =
            await (db.select(db.chatMessages)
                  ..orderBy([(m) => OrderingTerm.desc(m.seq)])
                  ..limit(limit))
                .get();
        return all.reversed.toList();
      });

  Future<void> clear() => db.delete(db.chatMessages).go();
}
