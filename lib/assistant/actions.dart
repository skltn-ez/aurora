/// What the engine can write, as plain values.
///
/// An asking card keeps its action as versioned JSON in the chat row, so
/// "Add it" still works after a restart. Unreadable payloads are ignored.
library;

import 'package:aurora/assistant/assistant.dart';

/// Version of the JSON written into chat rows.
const int payloadVersion = 1;

sealed class AssistantAction {
  const AssistantAction();

  CardKind get cardKind;

  /// The JSON "t" value.
  String get type;

  /// The existing task, habit or fact this action changes, if any.
  String? get existingId => null;

  /// Always asks first, whatever the setting says.
  bool get alwaysAsks => false;

  /// Asks first when the request came from an AI service.
  bool get asksWhenFromService => false;

  /// Runs even when "Ask before adding" is on (a timer must not wait).
  bool get runsRightAway => false;

  Map<String, Object?> toJson();
}

/// A repeating task is written as its own row; [repeat] is '', 'day',
/// 'weekday' or 'week' (the repository's own words).
final class AddTaskAction extends AssistantAction {
  const AddTaskAction({
    required this.title,
    required this.day,
    this.timeMinutes,
    this.leadMinutes = 0,
    this.repeat = '',
    this.groupId,
    this.groupName,
  });

  final String title;
  final String day;
  final int? timeMinutes;
  final int leadMinutes;
  final String repeat;

  /// The group to place the task in, or null.
  final String? groupId;

  /// The group name shown on the card, or null.
  final String? groupName;

  @override
  CardKind get cardKind => CardKind.task;

  @override
  String get type => 'addTask';

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'title': title,
    'day': day,
    'time': timeMinutes,
    'lead': leadMinutes,
    'repeat': repeat,
    'groupId': groupId,
    'groupName': groupName,
  };
}

/// The longest timer a message may start: a full day.
const int maxTimerSeconds = 24 * 60 * 60;

/// Start a countdown timer. It counts from [fromUtc] (the moment the message
/// was sent), so time spent asking an AI service never makes it late.
final class StartTimerAction extends AssistantAction {
  const StartTimerAction({required this.seconds, this.name = '', this.fromUtc});

  final int seconds;
  final String name;
  final DateTime? fromUtc;

  @override
  CardKind get cardKind => CardKind.change;

  @override
  String get type => 'startTimer';

  @override
  bool get runsRightAway => true;

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'seconds': seconds,
    'name': name,
    'from': fromUtc?.millisecondsSinceEpoch,
  };
}

/// Pause, resume, cancel or add time to a timer that is going.
final class ChangeTimerAction extends AssistantAction {
  const ChangeTimerAction({
    required this.timerId,
    required this.kind,
    required this.name,
    this.seconds = 0,
  });

  final String timerId;

  /// 'cancel', 'pause', 'resume' or 'addTime'.
  final String kind;
  final String name;

  /// How many seconds to add, for 'addTime'.
  final int seconds;

  @override
  CardKind get cardKind => CardKind.change;

  @override
  String get type => 'changeTimer';

  @override
  String get existingId => timerId;

  @override
  bool get runsRightAway => true;

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'id': timerId,
    'kind': kind,
    'name': name,
    'seconds': seconds,
  };
}

final class AddHabitAction extends AssistantAction {
  const AddHabitAction({
    required this.name,
    required this.kind,
    required this.weekdays,
    this.goal,
    this.unit = '',
    this.reminderMinutes,
    this.everyMinutes,
    this.untilMinutes,
    this.note = '',
    this.atMost = false,
  });

  final String name;

  /// 'check', 'count' or 'steps'.
  final String kind;

  /// ISO weekdays, 0 = Monday.
  final List<int> weekdays;
  final int? goal;
  final String unit;

  /// The first reminder of the day, or null.
  final int? reminderMinutes;

  /// The gap between reminders when the habit rings more than once a day, or
  /// null for a habit that reminds once. [reminderMinutes] is the first one.
  final int? everyMinutes;

  /// The last minute of the day a repeating reminder may ring at, or null for
  /// the default end. Only read when [everyMinutes] is set.
  final int? untilMinutes;

  /// The user's reason or method for the habit, or ''.
  final String note;

  /// True when [goal] is the most a day may have (a counted habit only).
  final bool atMost;

  @override
  CardKind get cardKind => CardKind.habit;

  @override
  String get type => 'addHabit';

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'name': name,
    'kind': kind,
    'weekdays': weekdays,
    'goal': goal,
    'unit': unit,
    'reminder': reminderMinutes,
    'every': everyMinutes,
    'until': untilMinutes,
    'note': note,
    'atMost': atMost,
  };
}

/// A change to a habit that exists. Each field null (or false) keeps what the
/// habit has: [note] null keeps it and '' removes it; [goal] null keeps it;
/// [atMost] null keeps the limit setting. [unit] and [name] are for the card.
final class ChangeHabitAction extends AssistantAction {
  const ChangeHabitAction({
    required this.habitId,
    required this.name,
    this.unit = '',
    this.note,
    this.goal,
    this.atMost,
  });

  final String habitId;

  /// The habit's name as it is now.
  final String name;

  /// The habit's unit as it is now, for the card's words.
  final String unit;
  final String? note;
  final int? goal;
  final bool? atMost;

  @override
  CardKind get cardKind => CardKind.habit;

  @override
  String get type => 'changeHabit';

  @override
  String get existingId => habitId;

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'id': habitId,
    'name': name,
    'unit': unit,
    'note': note,
    'goal': goal,
    'atMost': atMost,
  };
}

final class LogHabitAction extends AssistantAction {
  const LogHabitAction({
    required this.habitId,
    required this.name,
    required this.amount,
  });

  final String habitId;
  final String name;
  final int amount;

  @override
  CardKind get cardKind => CardKind.habit;

  @override
  String get type => 'logHabit';

  @override
  String get existingId => habitId;

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'id': habitId,
    'name': name,
    'amount': amount,
  };
}

final class CompleteTaskAction extends AssistantAction {
  const CompleteTaskAction({
    required this.taskId,
    required this.title,
    required this.day,
  });

  final String taskId;
  final String title;

  /// The occurrence that is marked done (only that day for a repeat).
  final String day;

  @override
  CardKind get cardKind => CardKind.change;

  @override
  String get type => 'complete';

  @override
  String get existingId => taskId;

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'id': taskId,
    'title': title,
    'day': day,
  };
}

final class ChangeTaskAction extends AssistantAction {
  const ChangeTaskAction({
    required this.taskId,
    required this.title,
    this.newTitle,
    this.day,
    this.timeMinutes,
    this.leadMinutes,
    this.groupName,
    this.createsGroup = false,
    this.shownTime,
    this.repeat = '',
  });

  final String taskId;

  /// The title as it is now.
  final String title;
  final String? newTitle;
  final String? day;
  final int? timeMinutes;
  final int? leadMinutes;

  /// The group (category) to move the task into, by name, or null to leave
  /// the task where it is. A group that does not exist is created first.
  final String? groupName;

  /// True when [groupName] did not exist when the card was made, so the card
  /// can say so. The runner decides again when it runs.
  final bool createsGroup;

  /// The task's time and repeat after the change. For the card only: a new
  /// day is shown with the time and repeat it keeps.
  final int? shownTime;
  final String repeat;

  @override
  CardKind get cardKind => CardKind.change;

  @override
  String get type => 'change';

  @override
  String get existingId => taskId;

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'id': taskId,
    'title': title,
    'newTitle': newTitle,
    'day': day,
    'time': timeMinutes,
    'lead': leadMinutes,
    'groupName': groupName,
    'createsGroup': createsGroup,
    'shownTime': shownTime,
    'repeat': repeat,
  };
}

/// Make a new task group (category) called [name].
final class CreateGroupAction extends AssistantAction {
  const CreateGroupAction({required this.name});

  final String name;

  @override
  CardKind get cardKind => CardKind.category;

  @override
  String get type => 'createGroup';

  @override
  Map<String, Object?> toJson() => {'t': type, 'name': name};
}

final class DeleteTaskAction extends AssistantAction {
  const DeleteTaskAction({required this.taskId, required this.title});

  final String taskId;
  final String title;

  @override
  CardKind get cardKind => CardKind.change;

  @override
  String get type => 'delete';

  @override
  String get existingId => taskId;

  @override
  bool get alwaysAsks => true;

  @override
  Map<String, Object?> toJson() => {'t': type, 'id': taskId, 'title': title};
}

/// "Delete the most recently added task": always asks.
final class DeleteLastTaskAction extends AssistantAction {
  const DeleteLastTaskAction({required this.taskId, required this.title});

  final String taskId;
  final String title;

  @override
  CardKind get cardKind => CardKind.change;

  @override
  String get type => 'deleteLast';

  @override
  String get existingId => taskId;

  @override
  bool get alwaysAsks => true;

  @override
  Map<String, Object?> toJson() => {'t': type, 'id': taskId, 'title': title};
}

/// One food line of a meal. Values are for the eaten quantity.
final class MealLine {
  const MealLine({
    required this.name,
    required this.kcal,
    this.protein = 0,
    this.carbs = 0,
    this.fat = 0,
    this.estimated = false,
  });

  final String name;
  final int kcal;
  final double protein;
  final double carbs;
  final double fat;

  /// True when the values are a guess, shown as one on the card.
  final bool estimated;

  Map<String, Object?> toJson() => {
    'name': name,
    'kcal': kcal,
    'p': protein,
    'c': carbs,
    'f': fat,
    if (estimated) 'est': true,
  };
}

final class AddMealAction extends AssistantAction {
  const AddMealAction({required this.mealType, required this.lines});

  /// 'breakfast', 'lunch', 'dinner' or 'snack'.
  final String mealType;
  final List<MealLine> lines;

  @override
  CardKind get cardKind => CardKind.meal;

  @override
  String get type => 'meal';

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'type': mealType,
    'items': [for (final l in lines) l.toJson()],
  };
}

final class AddSpendingAction extends AssistantAction {
  const AddSpendingAction({
    required this.income,
    required this.amountMinor,
    required this.categoryName,
    required this.day,
    this.categoryId,
    this.note = '',
    this.currency = 'Rs',
  });

  final bool income;
  final int amountMinor;
  final String categoryName;
  final String? categoryId;
  final String note;
  final String day;
  final String currency;

  @override
  CardKind get cardKind => CardKind.money;

  @override
  String get type => 'spend';

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'income': income,
    'minor': amountMinor,
    'category': categoryName,
    'categoryId': categoryId,
    'note': note,
    'day': day,
    'currency': currency,
  };
}

final class RememberAction extends AssistantAction {
  const RememberAction({required this.text, required this.topic});

  final String text;

  /// 'routine', 'food', 'money' or 'talk'.
  final String topic;

  @override
  CardKind get cardKind => CardKind.memory;

  @override
  String get type => 'remember';

  @override
  bool get asksWhenFromService => true;

  @override
  Map<String, Object?> toJson() => {'t': type, 'text': text, 'topic': topic};
}

final class ForgetAction extends AssistantAction {
  const ForgetAction({required this.factId, required this.text});

  final String factId;
  final String text;

  @override
  CardKind get cardKind => CardKind.memory;

  @override
  String get type => 'forget';

  @override
  String get existingId => factId;

  @override
  bool get asksWhenFromService => true;

  @override
  Map<String, Object?> toJson() => {'t': type, 'id': factId, 'text': text};
}

/// A noticed pattern waiting for "Yes" or "No". Only ever shown on a card.
final class PatternAction extends AssistantAction {
  const PatternAction({required this.proposalId, required this.text});

  final String proposalId;
  final String text;

  @override
  CardKind get cardKind => CardKind.memory;

  @override
  String get type => 'pattern';

  @override
  bool get alwaysAsks => true;

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'proposal': proposalId,
    'text': text,
  };
}

/// The longest "remind me before" the assistant accepts: 30 days.
const int maxLeadMinutes = 30 * 1440;

final class AddWishAction extends AssistantAction {
  const AddWishAction({
    required this.name,
    required this.priceMinor,
    required this.plan,
    this.targetMonth,
    this.monthlyMinor,
  });

  final String name;
  final int priceMinor;

  /// 'time' (with [targetMonth]) or 'amount' (with [monthlyMinor]).
  final String plan;
  final String? targetMonth;
  final int? monthlyMinor;

  @override
  CardKind get cardKind => CardKind.wish;

  @override
  String get type => 'addWish';

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'name': name,
    'price': priceMinor,
    'plan': plan,
    'target': targetMonth,
    'monthly': monthlyMinor,
  };
}

/// Money set aside for [wishId], or taken back from it when [back] is true.
final class WishMoneyAction extends AssistantAction {
  const WishMoneyAction({
    required this.wishId,
    required this.name,
    required this.amountMinor,
    required this.back,
    this.clamped = false,
  });

  final String wishId;
  final String name;
  final int amountMinor;
  final bool back;

  /// True when a take back was more than was saved and was lowered to it.
  final bool clamped;

  @override
  CardKind get cardKind => CardKind.wish;

  @override
  String get type => 'wishMoney';

  @override
  String get existingId => wishId;

  @override
  Map<String, Object?> toJson() => {
    't': type,
    'id': wishId,
    'name': name,
    'amount': amountMinor,
    'back': back,
    'clamped': clamped,
  };
}

/// The longest a task group (category) name may be: the group sheet's own rule.
const int kGroupNameMax = 20;

/// [text] with its first letter as a capital. Words with their own capitals,
/// such as "iPhone", stay as typed.
String sentenceCase(String text) {
  if (text.isEmpty) return text;
  final first = text.split(' ').first;
  if (first != first.toLowerCase()) return text;
  return text[0].toUpperCase() + text.substring(1);
}
