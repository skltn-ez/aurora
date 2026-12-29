/// Pure Dart models for the built-in offline agent.
library;

/// A wall-clock time with no date or time zone.
class LocalTime {
  const LocalTime(this.hour, this.minute)
    : assert(hour >= 0 && hour <= 23),
      assert(minute >= 0 && minute <= 59);

  final int hour;
  final int minute;

  int get minutesSinceMidnight => hour * 60 + minute;

  @override
  String toString() {
    final String h = hour.toString().padLeft(2, '0');
    final String m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  bool operator ==(Object other) {
    return other is LocalTime && other.hour == hour && other.minute == minute;
  }

  @override
  int get hashCode => Object.hash(hour, minute);
}

/// A half-open character range in the original input text.
class AgentSpan {
  const AgentSpan(this.start, this.end)
    : assert(start >= 0),
      assert(end >= start);

  final int start;
  final int end;

  int get length => end - start;

  /// The original text this span points at.
  String textIn(String source) {
    final int safeStart = start.clamp(0, source.length);
    final int safeEnd = end.clamp(safeStart, source.length);
    return source.substring(safeStart, safeEnd);
  }

  @override
  String toString() => 'AgentSpan($start, $end)';

  @override
  bool operator ==(Object other) {
    return other is AgentSpan && other.start == start && other.end == end;
  }

  @override
  int get hashCode => Object.hash(start, end);
}

/// Character spans that the parser understood, for highlighting on screen.
class AgentSpans {
  const AgentSpans({this.title, this.time, this.amount});

  final AgentSpan? title;
  final AgentSpan? time;
  final AgentSpan? amount;

  static const AgentSpans none = AgentSpans();
}

/// Per-serving nutrition values for one food.
class FoodEntry {
  const FoodEntry(
    this.name, {
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  final String name;
  final double kcal;
  final double protein;
  final double carbs;
  final double fat;

  @override
  String toString() => '$name (${kcal.toStringAsFixed(0)} kcal)';
}

/// One eaten food with its quantity and the nutrition for that quantity.
class MealItem {
  const MealItem({
    required this.name,
    this.quantity = 1,
    this.kcal,
    this.protein,
    this.carbs,
    this.fat,
    this.estimated = false,
  });

  final String name;
  final double quantity;

  /// Values for the eaten quantity, or null when the food is unknown.
  final double? kcal;
  final double? protein;
  final double? carbs;
  final double? fat;

  /// True when the values are a guess the user should see marked as one.
  final bool estimated;

  bool get isKnown => kcal != null;

  @override
  String toString() {
    final String q = quantity == quantity.roundToDouble()
        ? quantity.toInt().toString()
        : quantity.toString();
    return '$q x $name${kcal == null ? '' : ' (${kcal!.toStringAsFixed(0)} kcal)'}';
  }
}

/// What the user asked the local agent to do.
sealed class LocalAgentResult {
  const LocalAgentResult({this.spans = AgentSpans.none});

  final AgentSpans spans;
}

enum RepeatType { never, daily, weekdays, weekly }

/// Task repeat rule. Weekly days use [DateTime.monday] through
/// [DateTime.sunday] (1 to 7).
class TaskRepeat {
  const TaskRepeat._(this.type, this.days);

  const TaskRepeat.never() : this._(RepeatType.never, const <int>{});

  const TaskRepeat.daily() : this._(RepeatType.daily, const <int>{});

  const TaskRepeat.weekdays() : this._(RepeatType.weekdays, const <int>{});

  factory TaskRepeat.weekly(Set<int> days) {
    final Set<int> clean = days
        .where((int day) => day >= DateTime.monday && day <= DateTime.sunday)
        .toSet();
    if (clean.isEmpty) {
      return const TaskRepeat.never();
    }
    return TaskRepeat._(RepeatType.weekly, Set<int>.unmodifiable(clean));
  }

  final RepeatType type;
  final Set<int> days;

  bool get isNever => type == RepeatType.never;

  @override
  String toString() => switch (type) {
    RepeatType.never => 'never',
    RepeatType.daily => 'daily',
    RepeatType.weekdays => 'weekdays',
    RepeatType.weekly => 'weekly on $days',
  };

  @override
  bool operator ==(Object other) {
    if (other is! TaskRepeat || other.type != type) {
      return false;
    }
    if (days.length != other.days.length) {
      return false;
    }
    return days.containsAll(other.days);
  }

  @override
  int get hashCode => Object.hash(type, Object.hashAllUnordered(days));
}

/// How sure the built-in parser is that a sentence asks for a new task.
enum TaskBasis {
  /// The user asked for it ("remind me to", "add"), or said a time.
  clear,

  /// Bare words with only a day: "water the plants tomorrow".
  dayOnly,

  /// Bare words with no day and no time: "sounds good to me".
  guess,
}

final class AddTask extends LocalAgentResult {
  const AddTask({
    required this.title,
    required this.day,
    this.time,
    this.leadMinutes = 0,
    this.repeat = const TaskRepeat.never(),
    this.group,
    this.basis = TaskBasis.clear,
    super.spans,
  });

  final String title;
  final DateTime day;
  final LocalTime? time;
  final int leadMinutes;
  final TaskRepeat repeat;

  /// The group (category) to put the new task in, by name. The runner makes
  /// the group first when it does not exist yet, in the same undoable step.
  final String? group;

  /// Set by the built-in parser; an answer from the AI is always clear.
  final TaskBasis basis;
}

enum HabitKind { check, count, steps }

final class AddHabit extends LocalAgentResult {
  const AddHabit({
    required this.name,
    required this.kind,
    required this.goal,
    required this.unit,
    this.repeat = const TaskRepeat.daily(),
    this.time,
    this.everyMinutes,
    this.untilMinutes,
    this.note = '',
    this.atMost = false,
    super.spans,
  });

  final String name;
  final HabitKind kind;
  final double goal;
  final String unit;
  final TaskRepeat repeat;
  final LocalTime? time;

  /// The gap between two reminders of one day. Null when it rings once.
  final int? everyMinutes;

  /// The last minute of the day it may ring at, in minutes since midnight.
  final int? untilMinutes;

  /// The user's own reason or method for the habit, or ''.
  final String note;

  /// True when [goal] is the most a day may have, not a target.
  final bool atMost;
}

final class LogHabit extends LocalAgentResult {
  const LogHabit({required this.habit, this.amount = 1, super.spans});

  final String habit;
  final double amount;
}

/// A change to a habit that already exists: its note, its goal or its limit.
/// Only what is set changes: [goal] 0 keeps the goal, [atMostChange] '' keeps
/// the limit, [note] '' keeps the note unless [clearNote] is set.
final class ChangeHabit extends LocalAgentResult {
  const ChangeHabit({
    required this.habit,
    this.note = '',
    this.goal = 0,
    this.atMostChange = '',
    this.clearNote = false,
    super.spans,
  });

  /// The habit's name as the user said it.
  final String habit;
  final String note;
  final double goal;

  /// '', 'at_most' (make the goal a limit) or 'at_least' (no longer a limit).
  final String atMostChange;
  final bool clearNote;
}

/// Start a countdown timer. A [length] of zero means no length was said yet
/// ("set a timer"), and the app asks for one before starting a second timer.
final class StartTimer extends LocalAgentResult {
  const StartTimer({required this.length, this.name = '', super.spans});

  final Duration length;

  /// What the timer is for, capitalised, or '' when nothing was said.
  final String name;
}

enum TimerChangeKind { cancel, pause, resume, addTime }

/// A change to a timer that is already going. [name] is null when the user
/// did not name one, so the only active timer is meant.
final class ChangeTimer extends LocalAgentResult {
  const ChangeTimer({
    required this.kind,
    this.name,
    this.all = false,
    this.amount = Duration.zero,
    super.spans,
  });

  final TimerChangeKind kind;
  final String? name;

  /// "Cancel all timers": every one that is going.
  final bool all;

  /// How much time to add, for [TimerChangeKind.addTime].
  final Duration amount;
}

/// A question about the timers that are going. [name] is null for "any
/// timers running" or "how long is left on my timer".
final class TimerQuestion extends LocalAgentResult {
  const TimerQuestion({this.name, super.spans});

  final String? name;
}

/// A wish from the user's wishlist, before the app has matched it or asked
/// for what is missing. [priceMinor], [months] and [monthlyMinor] may each
/// be null.
final class AddWish extends LocalAgentResult {
  const AddWish({
    required this.name,
    this.priceMinor,
    this.months,
    this.monthlyMinor,
    super.spans,
  });

  final String name;
  final int? priceMinor;
  final int? months;
  final int? monthlyMinor;
}

/// Money set aside for a wish, or taken back from it.
final class WishMoney extends LocalAgentResult {
  const WishMoney({
    required this.name,
    required this.amountMinor,
    this.back = false,
    super.spans,
  });

  /// The wish named the way the user said it.
  final String name;
  final int amountMinor;

  /// True for "take 1,000 back from the phone".
  final bool back;
}

/// A question about the wishlist, or about one wish by [name].
final class WishQuestion extends LocalAgentResult {
  const WishQuestion({this.name, super.spans});

  final String? name;
}

enum ListKind { tasks, events, day, habits, meals, spending }

/// A request to see one of the app's own lists. [day] is a `yyyy-MM-dd` day;
/// for spending [endDay] is the last day of a range such as this week.
final class ListItems extends LocalAgentResult {
  const ListItems({required this.kind, required this.day, this.endDay});

  final ListKind kind;
  final String day;
  final String? endDay;

  String get lastDay => endDay ?? day;

  @override
  String toString() =>
      'ListItems(${kind.name}, $day${endDay == null ? '' : '..$endDay'})';
}

enum HabitQuestionKind {
  /// "how many coffees today", "how much water have I had".
  howMany,

  /// "am I over my coffee limit".
  over,

  /// "how is my coffee habit going".
  going,
}

/// A question about one habit, answered from the database. Never a change.
final class HabitQuestion extends LocalAgentResult {
  const HabitQuestion({required this.habit, required this.kind});

  final String habit;
  final HabitQuestionKind kind;
}

final class CompleteTask extends LocalAgentResult {
  const CompleteTask({
    required this.words,
    this.refersBack = false,
    super.spans,
  });

  /// The task (or habit) named the way the user said it. Empty when
  /// [refersBack] is true.
  final String words;

  /// True when the words name nothing themselves ("mark it done") and the
  /// thing is the one the recent messages last mentioned.
  final bool refersBack;
}

/// A change to a task the user already has. [words] is the task named the
/// way the user said it. Every change field is optional: null means keep
/// the current value.
final class ChangeTask extends LocalAgentResult {
  const ChangeTask({
    required this.words,
    this.day,
    this.time,
    this.title,
    this.leadMinutes,
    this.timeUnclear = false,
    this.shiftMinutes,
    this.group,
    super.spans,
  });

  final String words;
  final DateTime? day;

  /// The group (category) to move the task into, by name. Null means keep the
  /// group the task is in.
  final String? group;

  /// The new clock time. When [timeUnclear] is true the hour was said
  /// without am/pm ("move gym to 7") and the app picks the next matching
  /// o'clock for the task's own morning or evening.
  final LocalTime? time;
  final String? title;
  final int? leadMinutes;
  final bool timeUnclear;

  /// Move the task by this many minutes: positive later, negative earlier
  /// ("push my meeting by an hour" is 60). Null when no shift was said. The
  /// app applies it to the stored time and keeps the day.
  final int? shiftMinutes;
}

/// Make a new task group (category) called [name]. Nothing else changes.
final class CreateGroup extends LocalAgentResult {
  const CreateGroup({required this.name, super.spans});

  final String name;
}

/// Delete the task the user named with [words].
final class DeleteTask extends LocalAgentResult {
  const DeleteTask({required this.words, super.spans});

  final String words;
}

/// Delete the most recently added task.
final class DeleteLast extends LocalAgentResult {
  const DeleteLast({super.spans});
}

/// Undo the last change.
final class UndoLast extends LocalAgentResult {
  const UndoLast({super.spans});
}

/// A reminder command with a when but no title ("remind me tonight").
/// The app asks "What should I remind you about?" and keeps [day] and
/// [time] for the answer.
final class NeedsTitle extends LocalAgentResult {
  const NeedsTitle({required this.day, this.time, super.spans});

  final DateTime day;
  final LocalTime? time;
}

enum MealType { breakfast, lunch, dinner, snack }

final class AddMeal extends LocalAgentResult {
  const AddMeal({required this.items, required this.mealType, super.spans});

  final List<MealItem> items;
  final MealType mealType;

  bool get hasUnknownItems => items.any((MealItem item) => !item.isKnown);

  /// Sum of the known items, or null if any item has no calorie value.
  double? get totalKcal {
    if (hasUnknownItems) {
      return null;
    }
    return items.fold<double>(
      0,
      (double sum, MealItem item) => sum + item.kcal!,
    );
  }
}

sealed class MoneyResult extends LocalAgentResult {
  const MoneyResult({
    required this.amountMinorUnits,
    required this.category,
    required this.note,
    required this.day,
    required this.currency,
    super.spans,
  });

  /// The amount in minor units (for example cents or paise), never a float.
  final int amountMinorUnits;
  final String category;
  final String note;

  /// Date-only calendar day.
  final DateTime day;
  final String currency;
}

final class AddSpending extends MoneyResult {
  const AddSpending({
    required super.amountMinorUnits,
    required super.category,
    required super.note,
    required super.day,
    required super.currency,
    super.spans,
  });
}

final class AddIncome extends MoneyResult {
  const AddIncome({
    required super.amountMinorUnits,
    required super.category,
    required super.note,
    required super.day,
    required super.currency,
    super.spans,
  });
}

enum FactTopic { routine, food, money, talk }

final class RememberFact extends LocalAgentResult {
  const RememberFact({required this.text, required this.topic, super.spans});

  final String text;
  final FactTopic topic;
}

final class ForgetFact extends LocalAgentResult {
  const ForgetFact({required this.text, super.spans});

  final String text;
}

final class ListFacts extends LocalAgentResult {
  const ListFacts({super.spans});
}

enum SecretKind { password, pin, cardNumber, apiKey, otp }

final class RefusedSecret extends LocalAgentResult {
  const RefusedSecret({required this.kind}) : super(spans: AgentSpans.none);

  final SecretKind kind;

  String get message => switch (kind) {
    SecretKind.password => "I don't keep passwords in memory.",
    SecretKind.pin => "I don't keep PINs in memory.",
    SecretKind.cardNumber => "I don't keep card numbers in memory.",
    SecretKind.apiKey => "I don't keep API keys or tokens in memory.",
    SecretKind.otp => "I don't keep one-time codes in memory.",
  };
}

enum QuestionKind {
  whatsNext,
  tomorrow,
  today,
  yesterday,
  consistency,
  foodLeft,
  budgetLeft,
  weekSummary,
  billsDue,
}

final class Question extends LocalAgentResult {
  const Question({required this.kind, this.advice = false, super.spans});

  final QuestionKind kind;

  /// True for "what should I eat?": the AI answers it when it can, and the
  /// built-in answer is only the backup.
  final bool advice;
}

enum SmallTalkKind { greeting, thanks, capabilities, farewell }

/// Greetings, thanks and "what can you do" — nothing is stored.
final class SmallTalk extends LocalAgentResult {
  const SmallTalk({required this.kind, super.spans});

  final SmallTalkKind kind;
}

final class Several extends LocalAgentResult {
  const Several({required this.results, super.spans});

  final List<LocalAgentResult> results;
}

final class NotUnderstood extends LocalAgentResult {
  const NotUnderstood({
    required this.suggestion,
    this.asks = false,
    super.spans,
  });

  /// True when [suggestion] asks about this very message (what "it" is, which
  /// amount), instead of the general examples.
  final bool asks;

  final String suggestion;
}

/// Everything the local parser knows about the user's setup.
class LocalAgentContext {
  const LocalAgentContext({
    this.defaultReminderTime = const LocalTime(9, 0),
    this.defaultLeadMinutes = 10,
    this.currency = 'Rs',
    this.customCategories = const <String>[],
    this.habitNames = const <String>[],
    this.groupNames = const <String>[],
    this.foodEntries = const <FoodEntry>[],
    this.skipGroups = false,
    this.timerNames = const <String>[],
    this.wishNames = const <String>[],
  });

  /// The names of the timers going now, '' for one without a name.
  final List<String> timerNames;

  /// The names of the wishes not bought yet.
  final List<String> wishNames;

  final LocalTime defaultReminderTime;
  final int defaultLeadMinutes;
  final String currency;
  final List<String> customCategories;
  final List<String> habitNames;

  /// The names of the task groups (categories) the user already has.
  final List<String> groupNames;

  /// When true, "add … to Study group" is read as a plain task add, so the
  /// old group-word path can decide. Used for a grouping verb with no task.
  final bool skipGroups;

  final List<FoodEntry> foodEntries;
}
