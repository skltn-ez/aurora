/// What the Talk and Photo screens and the assistant engine agree on.
///
/// The screens only know these types. The engine behind them reads the
/// words, asks an AI service when there is a key, writes to the database and
/// keeps the conversation. `main` overrides [assistantProvider].
library;

import 'dart:typed_data';

import 'package:aurora/assistant/talk_list.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'talk_list.dart';

final assistantProvider = Provider<Assistant>(
  (ref) => throw UnimplementedError('override assistantProvider'),
);

/// What became of a send. Only a correction can be [kept] (nothing changed,
/// the old message stays) or [stopped] (the user cancelled).
enum SendOutcome { answered, kept, stopped }

abstract interface class Assistant {
  /// The conversation, oldest first. It is stored, so it is still there after
  /// the app restarts.
  Stream<List<ChatEntry>> watchChat();

  /// True while an answer is on its way.
  Stream<bool> watchThinking();

  /// Up to three short things the user could say now.
  Stream<List<String>> watchHints();

  /// Send what the user typed or said. Finishes when the answer is in the
  /// chat. Never throws: a problem becomes a [TextEntry]. A second call while
  /// one is running waits for its turn.
  ///
  /// [heard] marks words that came from the microphone. [replaces] is the id
  /// of a heard message that [text] corrects: its answer and what that added
  /// are swapped for the new ones in one step, or nothing changes at all.
  Future<SendOutcome> send(String text, {bool heard = false, String? replaces});

  /// Stop waiting for the answer that is on its way. Nothing is added.
  Future<void> cancel();

  /// "Add it" on a card that asks first. Safe to tap twice.
  Future<void> confirm(String cardId);

  /// "Don't add" on a card that asks first.
  Future<void> reject(String cardId);

  /// Take back exactly what this card added.
  Future<UndoAnswer> undo(String cardId);

  /// Clear the conversation. What was added stays.
  Future<void> clearChat();

  /// Delete the messages with [ids], or the whole conversation when [ids] is
  /// null. Only the messages go: tasks, meals and anything else they added
  /// stay. The result takes them back with [restoreMessages].
  Future<DeletedMessages> deleteMessages(Set<String>? ids);

  /// Put deleted messages back where they were.
  Future<void> restoreMessages(DeletedMessages deleted);

  /// Whether a photo can be read now, and why not.
  Future<PhotoReadiness> photoReadiness();

  /// Read a photo of food or a receipt. Never throws.
  Future<PhotoAnswer> readPhoto(Uint8List bytes, PhotoSubject subject);

  /// Stop reading the photo.
  void cancelPhoto();

  /// Add the meal the user checked. Returns a handle for [undoAdded].
  Future<AddedHandle> addMeal(FoodFound food, MealSlot slot);

  /// Add the receipt the user checked. Returns a handle for [undoAdded].
  Future<AddedHandle> addReceipt(ReceiptFound receipt);

  Future<UndoAnswer> undoAdded(AddedHandle handle);
}

enum UndoAnswer {
  done,

  /// Something newer changed the same thing, so it was left alone.
  changedSince,

  /// Already taken back, or the app has restarted since.
  gone,
}

/// Messages that were just deleted, kept so Undo can bring them back.
base class DeletedMessages {
  const DeletedMessages(this.count);

  final int count;
}

sealed class ChatEntry {
  const ChatEntry({required this.id});

  final String id;
}

/// Something the user said. [marks] are the parts Aurora understood.
final class UserEntry extends ChatEntry {
  const UserEntry({
    required super.id,
    required this.text,
    this.marks = const <TextMark>[],
    this.heard = false,
    this.canFix = false,
  });

  final String text;
  final List<TextMark> marks;

  /// It came from the microphone.
  final bool heard;

  /// It can still be corrected with everything its answer added.
  final bool canFix;
}

enum MarkKind { title, time, amount, money }

/// A half-open range in [UserEntry.text]. Marks never overlap.
final class TextMark {
  const TextMark(this.start, this.end, this.kind);

  final int start;
  final int end;
  final MarkKind kind;
}

/// A plain answer.
final class TextEntry extends ChatEntry {
  const TextEntry({
    required super.id,
    required this.text,
    this.action,
    this.list,
  });

  final String text;

  /// A button under the answer, when there is one place that helps.
  final TextAction? action;

  /// The readable list shown instead of the words, when the payload has one.
  final TalkList? list;
}

enum TextAction { openCamera, openKeys, openMemory }

enum CardKind { task, habit, meal, money, memory, change, category, wish }

enum CardState {
  /// Waiting for "Add it" or "Don't add".
  asking,

  /// Done. Edit and Undo are offered when [CardEntry.canEdit] and
  /// [CardEntry.canUndo] say so.
  added,

  /// Taken back. Shown faded.
  undone,

  /// The user said no. Shown faded.
  declined,
}

/// Something Aurora added or wants to add.
final class CardEntry extends ChatEntry {
  const CardEntry({
    required super.id,
    required this.kind,
    required this.state,
    required this.label,
    required this.title,
    this.detail = '',
    this.targetId,
    this.canUndo = false,
    this.canEdit = false,
    this.isTimer = false,
  });

  final CardKind kind;
  final CardState state;

  /// Small grey line, such as "Reminder set" or "Should I add this?".
  final String label;
  final String title;

  /// Second line, such as "Tomorrow, 8:00 am" or "Rs 450, Eating out".
  final String detail;

  /// The task, habit, meal, transaction or fact that Edit opens.
  final String? targetId;
  final bool canUndo;
  final bool canEdit;

  /// True for a countdown timer card, which shows the live timer instead of
  /// the ordinary title and detail.
  final bool isTimer;
}

enum PhotoSubject { food, receipt }

enum PhotoReadiness { ready, needsKey, offline }

enum MealSlot { breakfast, lunch, dinner, snack }

sealed class PhotoAnswer {
  const PhotoAnswer();
}

final class FoodFound extends PhotoAnswer {
  const FoodFound({required this.name, required this.parts});

  final String name;
  final List<FoodPart> parts;
}

/// One food on the plate, as it was found. The user changes [servings] in
/// steps; everything scales with it.
final class FoodPart {
  const FoodPart({
    required this.name,
    required this.kcal,
    this.proteinG = 0,
    this.carbsG = 0,
    this.fatG = 0,
    this.amount = '',
    this.servings = 1,
  });

  final String name;

  /// Values for one serving, which is what the photo shows.
  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;

  /// What one serving is, such as "150 g". May be empty.
  final String amount;
  final double servings;

  FoodPart withServings(double value) => FoodPart(
    name: name,
    kcal: kcal,
    proteinG: proteinG,
    carbsG: carbsG,
    fatG: fatG,
    amount: amount,
    servings: value,
  );
}

final class ReceiptFound extends PhotoAnswer {
  const ReceiptFound({
    required this.merchant,
    required this.amountMinor,
    required this.day,
    this.categoryId,
  });

  final String merchant;
  final int amountMinor;

  /// Day key, such as 2026-12-22.
  final String day;
  final String? categoryId;
}

/// The photo could not be used. [message] is ready to show.
final class PhotoProblem extends PhotoAnswer {
  const PhotoProblem(this.message, {this.action});

  final String message;
  final TextAction? action;
}

/// The user stopped it.
final class PhotoCancelled extends PhotoAnswer {
  const PhotoCancelled();
}

final class AddedHandle {
  const AddedHandle(this.id, this.targetId);

  final String id;
  final String targetId;
}
