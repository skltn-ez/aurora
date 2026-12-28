/// Shared types for the remote AI providers. Pure Dart: no Flutter, no database.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/local/src/models.dart';

/// The remote services a user can bring a key for.
enum AiService { claude, openai, gemini, own }

extension AiServiceText on AiService {
  String get displayName => switch (this) {
    AiService.claude => 'Claude',
    AiService.openai => 'OpenAI',
    AiService.gemini => 'Gemini',
    AiService.own => 'OpenAI-compatible',
  };
}

/// Answer quality from the `answerQuality` setting: high = Smarter,
/// mid = Balanced, low = Faster.
enum AnswerQuality { high, mid, low }

AnswerQuality answerQualityFromSetting(String? value) => switch (value) {
  'high' => AnswerQuality.high,
  'low' => AnswerQuality.low,
  _ => AnswerQuality.mid,
};

enum AiErrorKind {
  badKey,

  /// The key is real, but the service blocks the project it belongs to.
  accessBlocked,
  noCredit,
  rateLimited,
  server,
  refused,
  cutOff,
  badResponse,
  offline,
  timeout,
  cancelled,
  tooLarge,
  badRequest,
  unknownModel,
  inputTooLong,
  notConfigured,
  invalidKey,
  badImage,
  imageTooLarge,
}

/// A typed failure. Messages are fixed sentences: no key, body text, header
/// or URL is ever stored in or printed by this class.
final class AiError implements Exception {
  const AiError(this.kind, {this.service, this.retryAfter});

  final AiErrorKind kind;
  final AiService? service;
  final Duration? retryAfter;

  /// Only these errors make sense to retry with the next saved key.
  bool get fallbackable => switch (kind) {
    AiErrorKind.badKey ||
    AiErrorKind.accessBlocked ||
    AiErrorKind.noCredit ||
    AiErrorKind.rateLimited ||
    AiErrorKind.server => true,
    _ => false,
  };

  /// A short plain sentence for the user.
  String get userMessage => switch (kind) {
    AiErrorKind.badKey => 'That key was not accepted. Check it in Settings.',
    AiErrorKind.accessBlocked =>
      'Google knows this key but is blocking its project. Open Google AI '
          'Studio and look for a notice there.',
    AiErrorKind.noCredit =>
      'This key is out of credit or has reached its spending limit.',
    AiErrorKind.rateLimited => 'The AI service is busy. Try again in a moment.',
    AiErrorKind.server => 'The AI service had a problem. Try again later.',
    AiErrorKind.refused => 'The AI service would not answer that.',
    AiErrorKind.cutOff => 'The answer was cut short. Try a shorter request.',
    AiErrorKind.badResponse => 'The AI answer could not be read.',
    AiErrorKind.offline => 'No connection to the AI service.',
    AiErrorKind.timeout => 'The AI service took too long to answer.',
    AiErrorKind.cancelled => 'Cancelled.',
    AiErrorKind.tooLarge => 'The AI answer was too large.',
    AiErrorKind.badRequest => 'The AI service rejected the request.',
    AiErrorKind.unknownModel =>
      'That AI model is no longer available. Pick another answer quality.',
    AiErrorKind.inputTooLong =>
      'That message is too long. Shorten it and try again.',
    AiErrorKind.notConfigured => 'No AI key is saved.',
    AiErrorKind.invalidKey =>
      'That does not look like a full key. Paste it again.',
    AiErrorKind.badImage => 'That photo could not be read. Try another photo.',
    AiErrorKind.imageTooLarge => 'That photo is too large. Try a smaller one.',
  };

  @override
  String toString() =>
      'AiError(${kind.name}${service == null ? '' : ', ${service!.name}'})';
}

/// Lets the user stop a request. Cancelling makes the pending call throw
/// [AiErrorKind.cancelled] and aborts the HTTP request itself.
final class AiCancelToken {
  final Completer<void> _done = Completer<void>();

  bool get isCancelled => _done.isCompleted;

  /// Completes when [cancel] is called. Never completes with an error, so it
  /// is safe to use as an HTTP `abortTrigger`.
  Future<void> get abortTrigger => _done.future;

  void cancel() {
    if (!_done.isCompleted) {
      _done.complete();
    }
  }

  /// Completes with [future]'s value, or throws `cancelled` if cancelled first.
  Future<T> race<T>(Future<T> future) {
    if (isCancelled) {
      return Future<T>.error(const AiError(AiErrorKind.cancelled));
    }
    return Future.any<T>(<Future<T>>[
      future,
      _done.future.then<T>((_) => throw const AiError(AiErrorKind.cancelled)),
    ]);
  }
}

enum PhotoKind { food, receipt }

/// A photo scaled, flattened and re-encoded as JPEG with no metadata.
final class PreparedPhoto {
  const PreparedPhoto(this.jpegBytes, this.width, this.height);

  final Uint8List jpegBytes;
  final int width;
  final int height;

  String get base64 => base64Encode(jpegBytes);
}

/// App data the model may read to answer. Each entry is cleaned and capped
/// before it is sent.
final class AiAppData {
  const AiAppData({
    this.tasks = const <String>[],
    this.habits = const <String>[],
    this.habitLines = const <String>[],
    this.habitHistory = const <String>[],
    this.pastDays = const <String>[],
    this.foodToday = const <String>[],
    this.foodBefore = const <String>[],
    this.foodGoals = const <String>[],
    this.spendingThisMonth = const <String>[],
    this.groups = const <String>[],
    this.timerLines = const <String>[],
    this.wishLines = const <String>[],
  });

  final List<String> tasks;

  /// The habit names. Kept for every reader that wants bare names.
  final List<String> habits;

  /// One line per habit with its state today, such as "Coffee: at most 2
  /// cups a day, 4 today, 2 over". The prompt shows these when they are set.
  final List<String> habitLines;

  /// One line per habit with its kept days and recent history, such as
  /// "Water: kept 3 of 6 planned days in the last 7...". Earlier days only.
  final List<String> habitHistory;

  /// One line per earlier day with tasks, food and spending. Sent only when
  /// the question is about past days.
  final List<String> pastDays;

  /// One line per item saved today, with its meal type, amount, calories and
  /// macros: "Snack: Redbull, 330 ml, 660 kcal, 0 g protein, 200 g carbs,
  /// 0 g fat". Sent for every request about food, however the item was saved.
  final List<String> foodToday;

  /// One line per different food named in the request that was saved in the
  /// 30 days before today, newest first, at most five, each starting with its
  /// day: "2025-12-20: Redbull, 330 ml, 660 kcal, 0 g protein, 200 g carbs,
  /// 0 g fat". Empty when nothing named in the request was saved earlier.
  final List<String> foodBefore;

  /// The daily calorie and macro goals with what is left of each today.
  final List<String> foodGoals;
  final List<String> spendingThisMonth;

  /// The names of the task categories the user already has.
  final List<String> groups;

  /// Running timers with their time left, at most five.
  final List<String> timerLines;

  /// Active wishes with what is saved and what is still to go.
  final List<String> wishLines;
}

/// One request from the user. Memory facts are passed in already filtered by
/// the caller; [RemoteAgent] never reads the database.
final class AiRequest {
  const AiRequest({
    required this.text,
    required this.today,
    required this.timeZone,
    this.currency = 'Rs',
    this.memoryFacts = const <String>[],
    this.recent = const <String>[],
    this.now,
    this.data = const AiAppData(),
  });

  final String text;

  /// The local calendar date on the phone, date-only.
  final DateTime today;
  final String timeZone;
  final String currency;
  final List<String> memoryFacts;
  final List<String> recent;

  /// The local date and time on the phone, so "in 2 hours" can be counted.
  final DateTime? now;
  final AiAppData data;
}

/// What a text request produced: a plain answer and, when the model picked
/// an action, the app-level result to show or confirm.
final class AiUnderstanding {
  const AiUnderstanding({
    required this.text,
    this.result,
    this.hasQuestion = false,
    this.suggestions = const <String>[],
  });

  final String text;
  final LocalAgentResult? result;

  /// True when the service also sent a `question` action.
  final bool hasQuestion;

  /// Up to three short answers the user could tap next, when the service
  /// asked something. Empty when it gave none or the field was broken.
  final List<String> suggestions;
}

/// The result of reading a photo.
sealed class PhotoReading {
  const PhotoReading();
}

/// A meal estimated from a photo. Values are estimates.
final class PhotoFood extends PhotoReading {
  const PhotoFood({
    required this.meal,
    required this.portion,
    required this.confidence,
  });

  final AddMeal meal;
  final String portion;

  /// 0 to 1: how sure the model is of the estimate.
  final double confidence;
}

/// A spending line read from a receipt photo.
final class PhotoReceipt extends PhotoReading {
  const PhotoReceipt({required this.spending, required this.merchant});

  final AddSpending spending;
  final String merchant;
}

/// The photo was not food or a receipt.
final class PhotoUnrecognised extends PhotoReading {
  const PhotoUnrecognised(this.text);

  final String text;
}

/// Removes control characters and trims. Used on text that goes into prompts.
String cleanText(String value, int max) {
  final String stripped = value.replaceAll(
    RegExp(r'[\u0000-\u001F\u007F]'),
    ' ',
  );
  final String trimmed = stripped.trim();
  return trimmed.length > max ? trimmed.substring(0, max) : trimmed;
}
