/// What a check-in suggestion does when the user says yes, as plain data.
///
/// Each action is stored in the suggestion's payload as JSON. It records the
/// values the rule saw ("from"), so accepting later can tell whether the thing
/// changed in the meantime and refuse instead of overwriting it.
library;

/// A suggestion rule's output, before it is stored.
class SuggestionCandidate {
  const SuggestionCandidate({
    required this.key,
    required this.group,
    required this.kind,
    required this.title,
    required this.sentence,
    required this.action,
    this.lockText = '',
    this.rank = 50,
    this.day,
  });

  /// Stable identity, used for decline, accept and duplicate checks.
  final String key;

  /// 'schedule', 'food', 'money' or 'insights'.
  final String group;

  /// Suggestion kind for the store: 'task', 'habit', 'food', 'money'...
  final String kind;
  final String title;

  /// One sentence with the reason, in real numbers.
  final String sentence;
  final CheckInAction action;

  /// Lock-screen text, if this one may be notified. Empty = never notified.
  /// Must hold no amounts and no health facts.
  final String lockText;

  /// Lower ranks are more useful and are picked first.
  final int rank;

  /// Local day the suggestion is about, if any.
  final String? day;

  bool get notifiable => lockText.isNotEmpty;
}

/// Every action a suggestion can carry.
sealed class CheckInAction {
  const CheckInAction();

  String get type;

  Map<String, Object?> toJson();

  static CheckInAction fromJson(Map<String, Object?> json) {
    final moves = (json['moves'] as List<Object?>?) ?? const <Object?>[];
    return switch (json['type']) {
      'moveTasks' => MoveTasks(_moves(moves)),
      'planMornings' => PlanMornings(_moves(moves)),
      'habitTime' => SetHabitReminder(
        habitId: json['habitId']! as String,
        from: json['from'] as int?,
        to: json['to']! as int,
      ),
      'billReminder' => CreateBillReminder(
        billId: json['billId']! as String,
        billTitle: json['billTitle']! as String,
        dueDay: json['dueDay']! as String,
        billSettled: json['billSettled'] as bool? ?? false,
      ),
      'categoryLimit' => SetCategoryLimit(
        categoryId: json['categoryId']! as String,
        from: json['from']! as int,
        to: json['to']! as int,
      ),
      'calorieGoal' => SetCalorieGoal(
        from: json['from']! as int,
        to: json['to']! as int,
      ),
      'openDay' => OpenDay(json['day']! as String),
      final other => throw FormatException('unknown check-in action: $other'),
    };
  }

  static List<TaskMove> _moves(List<Object?> raw) => [
    for (final m in raw) TaskMove.fromJson((m as Map).cast<String, Object?>()),
  ];
}

/// One task moved to another day and minute. [fromDay] and [fromTime] are
/// what the rule saw; accepting refuses when they no longer match.
class TaskMove {
  const TaskMove({
    required this.taskId,
    required this.title,
    required this.fromDay,
    required this.fromTime,
    required this.toDay,
    required this.toTime,
  });

  final String taskId;
  final String title;
  final String fromDay;
  final int? fromTime;
  final String toDay;
  final int toTime;

  Map<String, Object?> toJson() => {
    'taskId': taskId,
    'title': title,
    'fromDay': fromDay,
    'fromTime': fromTime,
    'toDay': toDay,
    'toTime': toTime,
  };

  factory TaskMove.fromJson(Map<String, Object?> j) => TaskMove(
    taskId: j['taskId']! as String,
    title: j['title']! as String,
    fromDay: j['fromDay']! as String,
    fromTime: j['fromTime'] as int?,
    toDay: j['toDay']! as String,
    toTime: j['toTime']! as int,
  );
}

/// Move one task to a later hour on the same day.
final class MoveTasks extends CheckInAction {
  const MoveTasks(this.moves);
  final List<TaskMove> moves;

  @override
  String get type => 'moveTasks';

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'moves': [for (final m in moves) m.toJson()],
  };
}

/// Plan mornings: move open tasks to 9:00 on their own day.
final class PlanMornings extends CheckInAction {
  const PlanMornings(this.moves);
  final List<TaskMove> moves;

  @override
  String get type => 'planMornings';

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'moves': [for (final m in moves) m.toJson()],
  };
}

/// Change a habit's reminder time. [from] null means it had none.
final class SetHabitReminder extends CheckInAction {
  const SetHabitReminder({
    required this.habitId,
    required this.from,
    required this.to,
  });
  final String habitId;
  final int? from;
  final int to;

  @override
  String get type => 'habitTime';

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'habitId': habitId,
    'from': from,
    'to': to,
  };
}

/// Make a reminder task for a bill that is due soon.
final class CreateBillReminder extends CheckInAction {
  const CreateBillReminder({
    required this.billId,
    required this.billTitle,
    required this.dueDay,
    this.billSettled = false,
  });
  final String billId;
  final String billTitle;
  final String dueDay;
  final bool billSettled;

  /// The title of the reminder task this creates.
  String get taskTitle => 'Pay $billTitle';

  @override
  String get type => 'billReminder';

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'billId': billId,
    'billTitle': billTitle,
    'dueDay': dueDay,
    'billSettled': billSettled,
  };
}

/// Change a category's monthly limit (minor units).
final class SetCategoryLimit extends CheckInAction {
  const SetCategoryLimit({
    required this.categoryId,
    required this.from,
    required this.to,
  });
  final String categoryId;
  final int from;
  final int to;

  @override
  String get type => 'categoryLimit';

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'categoryId': categoryId,
    'from': from,
    'to': to,
  };
}

/// Change the daily calorie goal.
final class SetCalorieGoal extends CheckInAction {
  const SetCalorieGoal({required this.from, required this.to});
  final int from;
  final int to;

  @override
  String get type => 'calorieGoal';

  @override
  Map<String, Object?> toJson() => {'type': type, 'from': from, 'to': to};
}

/// Open a day for a look. Changes no data.
final class OpenDay extends CheckInAction {
  const OpenDay(this.day);
  final String day;

  @override
  String get type => 'openDay';

  @override
  Map<String, Object?> toJson() => {'type': type, 'day': day};
}
