/// Fakes for the assistant engine and the voice port, shared by the Talk
/// and Photo tests.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/platform/voice/voice.dart';

/// A scripted [Assistant]: the test pushes chat entries and reads back the
/// calls the screens made.
class FakeAssistant implements Assistant {
  final StreamController<List<ChatEntry>> _chat =
      StreamController<List<ChatEntry>>.broadcast(sync: true);
  final StreamController<bool> _thinking = StreamController<bool>.broadcast(
    sync: true,
  );
  final StreamController<List<String>> _hints =
      StreamController<List<String>>.broadcast(sync: true);

  List<ChatEntry> chat = <ChatEntry>[];
  final List<String> sent = <String>[];
  final List<({String text, bool heard, String? replaces})> sendCalls =
      <({String text, bool heard, String? replaces})>[];
  final List<String> confirmed = <String>[];
  final List<String> rejected = <String>[];
  final List<String> undoneCards = <String>[];
  final List<AddedHandle> undoneAdded = <AddedHandle>[];
  final List<(FoodFound, MealSlot)> addedMeals = <(FoodFound, MealSlot)>[];
  final List<ReceiptFound> addedReceipts = <ReceiptFound>[];
  final List<PhotoSubject> readSubjects = <PhotoSubject>[];

  UndoAnswer undoAnswer = UndoAnswer.done;
  UndoAnswer undoAddedAnswer = UndoAnswer.done;
  SendOutcome sendOutcome = SendOutcome.answered;
  PhotoReadiness readiness = PhotoReadiness.ready;
  PhotoAnswer photoAnswer = const PhotoCancelled();
  AddedHandle nextHandle = const AddedHandle('handle-1', 'target-1');
  bool cancelPhotoCalled = false;

  /// When set, [readPhoto] waits until [cancelPhoto] or [finishHeldPhoto], so
  /// a test can look at the reading state.
  bool holdPhoto = false;
  Completer<PhotoAnswer>? _held;

  /// When set, [send] waits until this completes.
  Completer<void>? sendBlock;

  /// Ends a held read with [photoAnswer].
  void finishHeldPhoto() {
    _held?.complete(photoAnswer);
    _held = null;
  }

  int clearChatCalls = 0;
  int readinessCalls = 0;

  void Function(String text)? onSend;

  @override
  Stream<List<ChatEntry>> watchChat() => _chat.stream;

  @override
  Stream<bool> watchThinking() => _thinking.stream;

  @override
  Stream<List<String>> watchHints() => _hints.stream;

  @override
  Future<SendOutcome> send(
    String text, {
    bool heard = false,
    String? replaces,
  }) async {
    sent.add(text);
    sendCalls.add((text: text, heard: heard, replaces: replaces));
    onSend?.call(text);
    final Completer<void>? block = sendBlock;
    if (block != null) await block.future;
    return sendOutcome;
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<void> confirm(String cardId) async => confirmed.add(cardId);

  @override
  Future<void> reject(String cardId) async => rejected.add(cardId);

  @override
  Future<UndoAnswer> undo(String cardId) async {
    undoneCards.add(cardId);
    return undoAnswer;
  }

  @override
  Future<void> clearChat() async => clearChatCalls++;

  /// What each delete asked for; null stands for the whole conversation.
  final List<Set<String>?> deletes = <Set<String>?>[];
  List<ChatEntry> _beforeDelete = <ChatEntry>[];

  @override
  Future<DeletedMessages> deleteMessages(Set<String>? ids) async {
    deletes.add(ids);
    _beforeDelete = chat;
    emit(<ChatEntry>[
      for (final ChatEntry e in chat)
        if (ids != null && !ids.contains(e.id)) e,
    ]);
    return DeletedMessages(_beforeDelete.length - chat.length);
  }

  @override
  Future<void> restoreMessages(DeletedMessages deleted) async =>
      emit(_beforeDelete);

  @override
  Future<PhotoReadiness> photoReadiness() async {
    readinessCalls++;
    return readiness;
  }

  @override
  Future<PhotoAnswer> readPhoto(Uint8List bytes, PhotoSubject subject) {
    readSubjects.add(subject);
    if (!holdPhoto) return Future<PhotoAnswer>.value(photoAnswer);
    return (_held = Completer<PhotoAnswer>()).future;
  }

  @override
  void cancelPhoto() {
    cancelPhotoCalled = true;
    // Like the engine: a cancelled read ends as PhotoCancelled.
    _held?.complete(const PhotoCancelled());
    _held = null;
  }

  @override
  Future<AddedHandle> addMeal(FoodFound food, MealSlot slot) async {
    addedMeals.add((food, slot));
    return nextHandle;
  }

  @override
  Future<AddedHandle> addReceipt(ReceiptFound receipt) async {
    addedReceipts.add(receipt);
    return nextHandle;
  }

  @override
  Future<UndoAnswer> undoAdded(AddedHandle handle) async {
    undoneAdded.add(handle);
    return undoAddedAnswer;
  }

  // ---------------------------------------------------------------
  // Test helpers
  // ---------------------------------------------------------------

  void emit(List<ChatEntry> entries) {
    chat = List<ChatEntry>.of(entries);
    _chat.add(chat);
  }

  void add(ChatEntry entry) => emit(<ChatEntry>[...chat, entry]);

  void setThinking(bool thinking) => _thinking.add(thinking);

  void setHints(List<String> hints) => _hints.add(hints);

  Future<void> close() => Future.wait<void>(<Future<void>>[
    _chat.close(),
    _thinking.close(),
    _hints.close(),
  ]);
}

/// A scripted [Voice]: the test pushes levels, partial words and problems.
class FakeVoice implements Voice {
  final StreamController<VoiceEvent> _events =
      StreamController<VoiceEvent>.broadcast(sync: true);

  int listenCount = 0;
  int finishCount = 0;
  int stopSpeakingCount = 0;
  final List<String> spoken = <String>[];
  final List<String> callOrder = <String>[];

  /// When true, [speak] waits until [finishSpeak] or [stopSpeaking] is
  /// called, so tests can see one answer being read before the next starts.
  bool holdSpeak = false;
  final List<Completer<void>> _speaking = <Completer<void>>[];

  /// What [finish] reports as heard.
  String finishHeard = '';

  /// When set, [listen] returns this stream instead of the shared one.
  Stream<VoiceEvent>? nextListen;

  @override
  Stream<VoiceEvent> listen() {
    listenCount++;
    callOrder.add('listen');
    return nextListen ?? _events.stream;
  }

  @override
  Future<void> finish() async {
    finishCount++;
    _events.add(Heard(finishHeard));
  }

  @override
  Future<void> speak(String text) async {
    callOrder.add('speak');
    spoken.add(text);
    if (!holdSpeak) return;
    final Completer<void> done = Completer<void>();
    _speaking.add(done);
    await done.future;
  }

  void finishSpeak() {
    if (_speaking.isNotEmpty) _speaking.removeAt(0).complete();
  }

  void finishAllSpeak() {
    for (final Completer<void> done in _speaking) {
      if (!done.isCompleted) done.complete();
    }
    _speaking.clear();
  }

  @override
  Future<void> stopSpeaking() async {
    callOrder.add('stop');
    stopSpeakingCount++;
    finishAllSpeak();
  }

  void emit(VoiceEvent event) => _events.add(event);

  void emitHeard(String text) => emit(Heard(text));

  Future<void> close() => _events.close();
}
