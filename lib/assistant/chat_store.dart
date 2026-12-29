/// Writes and reads the conversation rows. Reads and adds go through
/// [ChatRepository]. Changing a card's state rewrites one row's payload; the
/// repository has no method for that yet, so the one update is here.
library;

import 'dart:convert';

import 'package:aurora/assistant/actions.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/cards.dart';
import 'package:aurora/data/data.dart' hide MealItem;
import 'package:drift/drift.dart';

/// The rows [ChatStore.deleteMessages] took out.
final class DeletedRows extends DeletedMessages {
  DeletedRows(this.rows, this.cut, {required this.top, required this.left})
    : super(rows.length);

  final List<ChatMessage> rows;

  /// Rows that stayed but can't be corrected any more, as they were before.
  final List<ChatMessage> cut;

  /// The highest [ChatMessage.seq] before the delete, and after it.
  final int top;
  final int left;

  /// Whether the newest message went.
  bool get newest => left < top;
}

class ChatStore {
  ChatStore(this.db, this.chat);

  final AuroraDatabase db;
  final ChatRepository chat;

  /// A user message. Null [marks] means nothing is kept about the text (secrets).
  Future<String> addUser(
    String text,
    List<TextMark>? marks, {
    bool heard = false,
  }) async {
    final row = await chat.addMessage(
      who: 'me',
      body: text,
      payload: marks == null ? null : marksPayload(marks, heard: heard),
    );
    return row.id;
  }

  /// Deletes chat rows by id.
  Future<void> deleteRows(List<String> ids) async {
    if (ids.isEmpty) return;
    await (db.delete(db.chatMessages)..where((m) => m.id.isIn(ids))).go();
  }

  /// Deletes the rows with [ids], or every row when [ids] is null.
  Future<DeletedRows> deleteMessages(Set<String>? ids) =>
      db.transaction(() async {
        final all = await (db.select(
          db.chatMessages,
        )..orderBy([(m) => OrderingTerm.asc(m.seq)])).get();
        final gone = <ChatMessage>[];
        final cut = <String, ChatMessage>{};
        // The message each answer belongs to, and the one it would follow
        // once the deleted rows are out.
        ChatMessage? asked;
        ChatMessage? before;
        var askedGone = false;
        var left = 0;
        for (final row in all) {
          final deleted = ids == null || ids.contains(row.id);
          if (deleted) {
            gone.add(row);
          } else {
            left = row.seq;
          }
          if (row.who == 'me') {
            asked = row;
            askedGone = deleted;
            if (!deleted) before = row;
          } else if (deleted != askedGone) {
            final ChatMessage? touched = deleted ? asked : before;
            if (touched != null) cut[touched.id] = touched;
          }
        }
        final kept = <ChatMessage>[];
        for (final row in cut.values) {
          final payload = row.payload == null ? null : _decode(row.payload!);
          if (payload is! Map || payload['heard'] != true) continue;
          kept.add(row);
          await _setPayload(row.id, jsonEncode({...payload, turnCutKey: true}));
        }
        for (final row in gone) {
          await (db.delete(
            db.chatMessages,
          )..where((m) => m.id.equals(row.id))).go();
        }
        return DeletedRows(
          gone,
          kept,
          top: all.isEmpty ? 0 : all.last.seq,
          left: left,
        );
      });

  /// Puts back what [deleteMessages] took out. Messages sent since then stay
  /// below the ones that come back.
  Future<void> restoreMessages(DeletedRows deleted) => db.transaction(() async {
    if (deleted.newest) {
      // New rows count on from the highest number left, so they may have
      // taken the numbers of the deleted ones.
      final since = await (db.select(
        db.chatMessages,
      )..where((m) => m.seq.isBiggerThanValue(deleted.left))).get();
      for (final row in since) {
        await (db.update(
          db.chatMessages,
        )..where((m) => m.id.equals(row.id))).write(
          ChatMessagesCompanion(
            seq: Value(row.seq + deleted.top - deleted.left),
          ),
        );
      }
    }
    for (final row in deleted.rows) {
      await db
          .into(db.chatMessages)
          .insert(row, mode: InsertMode.insertOrIgnore);
    }
    for (final row in deleted.cut) {
      await _setPayload(row.id, row.payload);
    }
  });

  Future<void> _setPayload(String id, String? payload) =>
      (db.update(db.chatMessages)..where((m) => m.id.equals(id))).write(
        ChatMessagesCompanion(payload: Value(payload)),
      );

  Future<String> addText(
    String text,
    TextAction? action, {
    TalkList? list,
    List<String> suggestions = const <String>[],
    Map<String, Object?>? extra,
  }) async {
    final row = await chat.addMessage(
      who: 'text',
      body: text,
      payload: {
        'v': payloadVersion,
        'action': action?.name,
        if (list != null) 'list': list.toJson(),
        if (suggestions.isNotEmpty) 'suggestions': suggestions,
        ...?extra,
      },
    );
    return row.id;
  }

  Future<String> addCard(CardPayload card) async {
    final row = await chat.addMessage(
      who: 'card',
      body: card.title,
      kind: cardRowKind(card.kind),
      payload: card.toJson(),
    );
    return row.id;
  }

  /// The card in row [id], or null when the row is not a readable card.
  Future<CardPayload?> card(String id) async {
    final row = await (db.select(
      db.chatMessages,
    )..where((m) => m.id.equals(id))).getSingleOrNull();
    if (row == null || row.who != 'card' || row.payload == null) return null;
    return CardPayload.fromJson(_decode(row.payload!));
  }

  /// Replace the state, label and target of card row [id].
  Future<void> updateCard(String id, CardPayload card) async {
    await (db.update(db.chatMessages)..where((m) => m.id.equals(id))).write(
      ChatMessagesCompanion(
        kind: Value(cardRowKind(card.kind)),
        payload: Value(CardPayload.encode(card)),
      ),
    );
  }

  Future<void> clear() => chat.clear();
}

Object? _decode(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}
