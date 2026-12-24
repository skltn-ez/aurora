/// Up to three things the user could say now.
///
/// The chips belong to the newest message: answers to a question Aurora asked,
/// useful next steps after a card, or things taken from the user's own data
/// and the time of day. None is longer than [maxHintLength], and a name that
/// does not fit is replaced, never cut.
library;

import 'dart:convert';

import 'package:aurora/assistant/actions.dart';
import 'package:aurora/data/data.dart' hide MealItem;
import 'package:drift/drift.dart';

const int maxHintLength = 40;

/// How long the suggestions of a message stay useful.
const Duration hintsLife = Duration(minutes: 30);

/// Reads the newest row of the conversation and, when it has no suggestions
/// of its own, builds a few from the user's data.
class HintSource {
  HintSource({required this.db, required this.ctx, required this.tasks});

  final AuroraDatabase db;
  final AppClock ctx;
  final TaskRepository tasks;

  /// The chips to show now: those kept with the newest message while they are
  /// fresh, or else suggestions from the user's data and the time of day.
  Future<List<String>> compute() async {
    final rows =
        await (db.select(db.chatMessages)
              ..orderBy([(m) => OrderingTerm.desc(m.seq)])
              ..limit(1))
            .get();
    if (rows.isNotEmpty) {
      final row = rows.single;
      final at = DateTime.tryParse(row.atUtc)?.toUtc();
      final now = ctx.now().toUtc();
      final fresh =
          at != null && !at.isAfter(now) && now.difference(at) <= hintsLife;
      if (fresh) {
        final kept = suggestionsFromPayload(row.payload);
        if (kept.isNotEmpty) return kept;
        if (row.who == 'text' || row.who == 'aurora') {
          final asked = await forQuestion(row.body ?? '');
          if (asked.isNotEmpty) return asked;
        }
      }
    }
    // What was just asked is not offered again.
    final said =
        await (db.select(db.chatMessages)
              ..where((m) => m.who.equals('me'))
              ..orderBy([(m) => OrderingTerm.desc(m.seq)])
              ..limit(1))
            .get();
    return fromData(without: said.isEmpty ? null : said.single.body?.trim());
  }

  /// Answers a question Aurora asked, using simple rules for the questions
  /// the built-in assistant itself asks.
  Future<List<String>> forQuestion(String text) async {
    final question = text.trim();
    if (!question.endsWith('?')) return const <String>[];
    // A yes or no question takes yes or no.
    if (RegExp(
      r'^(?:should i|should we|do you|would you|are you|is it|can i|'
      r'shall i|want me to|does that)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      return ['Yes', 'No'];
    }
    // A question about a price or an amount has no safe short answer.
    if (RegExp(
          r'\b(?:price|amount|cost|pay|spend|spent|how much (?:money|is|was|did))\b',
          caseSensitive: false,
        ).hasMatch(question) &&
        !RegExp(
          r'\b(?:protein|calories|kcal|food|left)\b',
          caseSensitive: false,
        ).hasMatch(question)) {
      return const <String>[];
    }
    // "Which one do you mean: X or Y?" lists the names to answer with.
    if (RegExp(
      r'\b(?:which (?:one|task|habit|timer)|i found)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      final names = _namesInQuestion(question);
      if (names.length >= 2) return _clean(names);
    }
    // A question about a missing time gets two natural answers.
    if (RegExp(
      r'\b(?:what time|when should|when would|when do you|which day)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      if (RegExp(r'\bwhich day\b', caseSensitive: false).hasMatch(question)) {
        return _clean(['Tomorrow', 'Today']);
      }
      return ['At 6 pm', 'Tomorrow morning'];
    }
    return const <String>[];
  }

  /// Next steps that really work right after a card, built from what the card
  /// changed. Empty when the card offers no safe next step.
  Future<List<String>> forCard(AssistantAction action) async {
    final out = <String>[];
    switch (action) {
      case AddTaskAction(:final day, :final timeMinutes, :final leadMinutes):
        if (timeMinutes == null) {
          out.add('Set it for 6 pm');
        } else if (leadMinutes != 30 && _minutesAway(day, timeMinutes) > 30) {
          out.add('Remind me 30 min early');
        }
      case ChangeTaskAction(
        :final day,
        :final timeMinutes,
        :final leadMinutes,
        :final shownTime,
      ):
        final at = timeMinutes ?? shownTime;
        final when = day;
        if (at == null) {
          out.add('Set it for 6 pm');
        } else if (leadMinutes != 30 &&
            when != null &&
            _minutesAway(when, at) > 30) {
          out.add('Remind me 30 min early');
        }
      case StartTimerAction():
        out.add('Add 5 minutes');
      case ChangeTimerAction():
        out.add('Add 5 minutes');
      case AddSpendingAction(income: false):
        out.add('How much is left this month?');
      case AddMealAction():
        out.add('How much protein is left?');
      default:
        break;
    }
    return _clean(out);
  }

  /// Suggestions from the user's own data and the time of day.
  Future<List<String>> fromData({String? without}) async {
    final today = ctx.today();
    final hour = ctx.now().hour;
    final out = <String>[];

    // An unticked habit due today.
    final todayWeekday = weekdayOf(today);
    final habits = await db.select(db.habits).get();
    final entries = await (db.select(
      db.habitEntries,
    )..where((e) => e.day.equals(today))).get();
    final ticked = <String>{
      for (final e in entries)
        if (e.value > 0) e.habitId,
    };
    for (final habit in habits) {
      if (habit.kind == 'steps') continue;
      if (!parseWeekdays(habit.weekdays).contains(todayWeekday)) continue;
      if (ticked.contains(habit.id)) continue;
      final named = 'Mark ${habit.name} done';
      if (named.length <= maxHintLength) {
        out.add(named);
      } else {
        out.add('Which habits are left?');
      }
      break;
    }

    // An open task due today.
    final occurrences = await tasks.occurrencesBetween(today, today);
    if (occurrences.any((o) => !o.done)) {
      out.add('What do I have today?');
    }

    // A bill due this week.
    final weekEnd = addDays(today, 7);
    final bills =
        await (db.select(db.bills)..where(
              (b) =>
                  b.settled.equals(false) &
                  (b.dueDay.isBiggerThanValue(today) | b.dueDay.equals(today)) &
                  (b.dueDay.isSmallerThanValue(weekEnd) |
                      b.dueDay.equals(weekEnd)),
            ))
            .get();
    if (bills.isNotEmpty) {
      out.add('What bills are due?');
    }

    // A meal not logged at its usual hour.
    final meals = await (db.select(
      db.meals,
    )..where((m) => m.day.equals(today))).get();
    Set<String> types() => {
      for (final m in meals) m.mealType.trim().toLowerCase(),
    };
    final logged = types();
    if (hour >= 5 && hour < 11 && !logged.contains('breakfast')) {
      out.add('Log your breakfast');
    } else if (hour >= 11 && hour < 15 && !logged.contains('lunch')) {
      out.add('Log your lunch');
    } else if (hour >= 17 && hour < 22 && !logged.contains('dinner')) {
      out.add('Log your dinner');
    }

    // Evening: plan the next day.
    if (hour >= 21 || hour < 5) out.add('Plan tomorrow');

    return _clean(out.where((s) => s != without));
  }

  /// The stored suggestions from a chat row's payload, or none when the
  /// payload is gone, old or broken.
  List<String> suggestionsFromPayload(String? payload) {
    if (payload == null) return const <String>[];
    final Object? decoded;
    try {
      decoded = jsonDecode(payload);
    } on FormatException {
      return const <String>[];
    }
    return suggestionsFromDecoded(decoded);
  }

  /// The stored suggestions from an already decoded chat payload.
  List<String> suggestionsFromDecoded(Object? decoded) {
    if (decoded is! Map) return const <String>[];
    final Object? raw = decoded['suggestions'];
    if (raw is! List) return const <String>[];
    return _clean([
      for (final Object? v in raw)
        if (v is String) v,
    ]);
  }

  /// Minutes from now until [day] at [minutes], or a negative number when it
  /// has already passed.
  int _minutesAway(String day, int minutes) {
    final at = resolveLocal(ctx.zoneName, day, minutes, ctx.zones);
    return at.difference(ctx.now().toUtc()).inMinutes;
  }

  List<String> _namesInQuestion(String question) {
    final quoted = RegExp(r'"([^"]{1,40})"')
        .allMatches(question)
        .map((m) => m.group(1)!)
        .toList();
    if (quoted.isNotEmpty) return quoted;
    var body = question;
    final colon = body.indexOf(':');
    if (colon < 0) {
      final found = RegExp(
        r'\bI found\s+(.+?)(?:[.?]|$)',
        caseSensitive: false,
      ).firstMatch(body);
      if (found == null) return const <String>[];
      body = found.group(1)!;
    } else {
      body = body.substring(colon + 1);
    }
    body = body.replaceAll(RegExp(r'[?.!]+$'), '').trim();
    body = body.replaceFirst(RegExp(r'^I found\s+', caseSensitive: false), '');
    return body
        .split(RegExp(r'\s*(?:,|\bor\b|&|\band\b)\s*', caseSensitive: false))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  List<String> _clean(Iterable<String> raw) {
    final out = <String>[];
    for (final String value in raw) {
      final s = value.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (s.isEmpty || s.length > maxHintLength) continue;
      if (out.contains(s)) continue;
      out.add(s);
      if (out.length == 3) break;
    }
    return out;
  }
}
