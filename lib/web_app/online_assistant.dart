/// The assistant while Aurora online is open: built-in answers only. The
/// keys stay on the phone, so nothing here can reach an AI service.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/chat_store.dart';
import 'package:aurora/assistant/engine.dart';
import 'package:aurora/data/data.dart';

/// What Aurora says when the built-in answers run out.
const String kOnlineNoAiAnswer =
    'That one needs your AI, and its key stays on your phone. Ask me there '
    'and the answer shows up here too.';

/// What Talk says instead of starting a countdown here.
const String kOnlineRemindWord = "I'll remind you on your phone.";

/// The design's advice questions: they need the AI that stays on the phone.
final RegExp _hardQuestion = RegExp(
  r'\b(why|how (should|do|can|could)|suggest|advice|recommend|summar\w+|'
  r'explain|compare|plan my|help me|what do you think|ideas?)\b',
  caseSensitive: false,
);

/// A service that is never there, so every message takes the built-in path.
final class NoAiAgent implements AiAgent {
  const NoAiAgent();

  @override
  Future<RemoteOutcome<AiUnderstanding>> understand(
    AiRequest request, {
    AiCancelToken? cancel,
    Duration? limit,
  }) async => const RemoteUnavailable<AiUnderstanding>(
    RemoteUnavailableReason.noKey,
    '',
  );

  @override
  Future<RemoteOutcome<PhotoReading>> readPhoto(
    Uint8List rawImage,
    PhotoKind kind, {
    required DateTime today,
    String currency = 'Rs',
    AiCancelToken? cancel,
  }) async =>
      const RemoteUnavailable<PhotoReading>(RemoteUnavailableReason.noKey, '');

  @override
  Future<List<AiService>> order([
    RemoteOptions? options,
    bool photo = false,
  ]) async => const <AiService>[];
}

bool _needsAi(TextEntry entry) {
  if (entry.list != null) return false;
  final String text = entry.text;
  return text.startsWith("I didn't understand that.") ||
      text.startsWith("I can't do that yet.") ||
      text.startsWith("I don't know that one yet.") ||
      text.contains('Add an AI key in Settings') ||
      text.contains('With an AI key, added in Settings');
}

ChatEntry _rewrite(ChatEntry entry) {
  if (entry is TextEntry) {
    if (_needsAi(entry)) {
      return TextEntry(id: entry.id, text: kOnlineNoAiAnswer);
    }
    return entry;
  }
  if (entry is CardEntry) {
    if (entry.isTimer || entry.label.startsWith('Timer')) {
      return TextEntry(id: entry.id, text: kOnlineRemindWord);
    }
    if (entry.label == 'Reminder set') {
      return CardEntry(
        id: entry.id,
        kind: entry.kind,
        state: entry.state,
        label: kOnlineRemindWord,
        title: entry.title,
        detail: entry.detail,
        targetId: entry.targetId,
        canUndo: entry.canUndo,
        canEdit: entry.canEdit,
        isTimer: entry.isTimer,
      );
    }
  }
  return entry;
}

List<ChatEntry> _rewriteAll(List<ChatEntry> entries) =>
    entries.map(_rewrite).toList();

/// Wraps the built-in assistant so the two browser truths stay true: an
/// answer the built-in part cannot give is the NOAI sentence, and a reminder
/// or countdown is promised on the phone, not here.
final class OnlineAssistant implements Assistant {
  OnlineAssistant(this._inner, {AuroraDatabase? db, AppClock? ctx})
    : _store = db == null || ctx == null
          ? null
          : ChatStore(db, ChatRepository(db, ctx));

  final Assistant _inner;
  final ChatStore? _store;

  Future<void> dispose() async {
    final Assistant inner = _inner;
    if (inner is AssistantEngine) await inner.dispose();
  }

  @override
  Stream<List<ChatEntry>> watchChat() => _inner.watchChat().map(_rewriteAll);

  @override
  Stream<bool> watchThinking() => _inner.watchThinking();

  @override
  Stream<List<String>> watchHints() => _inner.watchHints();

  @override
  Future<SendOutcome> send(
    String text, {
    bool heard = false,
    String? replaces,
  }) async {
    final ChatStore? store = _store;
    if (store != null && replaces == null && _hardQuestion.hasMatch(text)) {
      await store.addUser(text, const <TextMark>[], heard: heard);
      await store.addText(kOnlineNoAiAnswer, null);
      return SendOutcome.answered;
    }
    return _inner.send(text, heard: heard, replaces: replaces);
  }

  @override
  Future<void> cancel() => _inner.cancel();

  @override
  Future<void> confirm(String cardId) => _inner.confirm(cardId);

  @override
  Future<void> reject(String cardId) => _inner.reject(cardId);

  @override
  Future<UndoAnswer> undo(String cardId) => _inner.undo(cardId);

  @override
  Future<void> clearChat() => _inner.clearChat();

  @override
  Future<DeletedMessages> deleteMessages(Set<String>? ids) =>
      _inner.deleteMessages(ids);

  @override
  Future<void> restoreMessages(DeletedMessages deleted) =>
      _inner.restoreMessages(deleted);

  @override
  Future<PhotoReadiness> photoReadiness() => _inner.photoReadiness();

  @override
  Future<PhotoAnswer> readPhoto(Uint8List bytes, PhotoSubject subject) =>
      _inner.readPhoto(bytes, subject);

  @override
  void cancelPhoto() => _inner.cancelPhoto();

  @override
  Future<AddedHandle> addMeal(FoodFound food, MealSlot slot) =>
      _inner.addMeal(food, slot);

  @override
  Future<AddedHandle> addReceipt(ReceiptFound receipt) =>
      _inner.addReceipt(receipt);

  @override
  Future<UndoAnswer> undoAdded(AddedHandle handle) => _inner.undoAdded(handle);
}

/// The built-in assistant for an open online copy, over [db] and [clock].
Assistant createOnlineAssistant(AuroraDatabase db, AppClock clock) {
  final SettingsRepository settings = SettingsRepository(db, clock);
  return OnlineAssistant(
    AssistantEngine(
      db: db,
      ctx: clock,
      remote: const NoAiAgent(),
      settings: settings,
      chat: ChatRepository(db, clock),
      tasks: TaskRepository(db, clock),
      habits: HabitRepository(db, clock),
      food: FoodRepository(db, clock),
      money: MoneyRepository(db, clock, settings),
      calendar: CalendarRepository(db, clock),
      memory: MemoryRepository(db, clock),
      history: HistoryRepository(db, clock),
      groups: GroupRepository(db, clock),
    ),
    db: db,
    ctx: clock,
  );
}
