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
