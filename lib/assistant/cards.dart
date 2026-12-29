/// Cards and rows: what a chat row says, and what the screen shows for it.
///
/// A card row keeps its state, its labels and its action as versioned JSON.
/// Rows that cannot be read are skipped, never guessed at.
library;

import 'dart:convert';

import 'package:aurora/assistant/actions.dart';
import 'package:aurora/assistant/action_json.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/timer_state.dart';
import 'package:aurora/data/data.dart' hide MealItem;

/// One card row: its state and the words shown on it.
final class CardPayload {
  const CardPayload({
    required this.kind,
    required this.state,
    required this.label,
    required this.title,
    required this.action,
    this.detail = '',
    this.target,
    this.suggestions = const <String>[],
  });

  final CardKind kind;
  final CardState state;
  final String label;
  final String title;
  final String detail;
  final String? target;
  final AssistantAction action;

  /// Next steps offered as chips under this card. Kept with the card, so
  /// they disappear with the next message and never show stale after a
  /// restart.
  final List<String> suggestions;

  /// A new asking card for [action], with the words for "Should I add this?".
  factory CardPayload.asking(
    AssistantAction action, {
    required String today,
    String currency = 'Rs',
  }) {
    final words = describe(action, today: today, currency: currency);
    return CardPayload(
      kind: action.cardKind,
      state: CardState.asking,
      label: labelFor(action, CardState.asking),
      title: words.$1,
      detail: words.$2,
      target: action.existingId,
      action: action,
    );
  }

  CardPayload withState(
    CardState next, {
    String? target,
    List<String>? suggestions,
  }) => CardPayload(
    kind: kind,
    state: next,
    label: labelFor(action, next),
    title: title,
    detail: detail,
    target: target ?? this.target,
    action: action,
    suggestions: suggestions ?? this.suggestions,
  );

  Map<String, Object?> toJson() => {
    'v': payloadVersion,
    'kind': kind.name,
    'state': state.name,
    'label': label,
    'title': title,
    'detail': detail,
    'target': target,
    'action': action.toJson(),
    if (suggestions.isNotEmpty) 'suggestions': suggestions,
  };

  /// Null when the payload is not a version this build can read.
  static CardPayload? fromJson(Object? raw) {
    if (raw is! Map || raw['v'] != payloadVersion) return null;
    final action = actionFromJson(raw['action']);
    final kind = _enumNamed(CardKind.values, raw['kind']);
    final state = _enumNamed(CardState.values, raw['state']);
    if (action == null || kind == null || state == null) return null;
    return CardPayload(
      kind: kind,
      state: state,
      label: _text(raw['label']),
      title: _text(raw['title']),
      detail: _text(raw['detail']),
      target: raw['target'] is String ? raw['target'] as String : null,
      action: action,
      suggestions: _suggestionList(raw['suggestions']),
    );
  }

  static String encode(CardPayload p) => jsonEncode(p.toJson());
}

T? _enumNamed<T extends Enum>(List<T> values, Object? name) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return null;
}

String _text(Object? v) => v is String ? v : '';

List<String> _suggestionList(Object? raw) {
  if (raw is! List || raw.length > 3) return const <String>[];
  final out = <String>[];
  for (final Object? entry in raw) {
    if (entry is! String) return const <String>[];
    final text = entry.trim();
    if (text.isEmpty ||
        text.length > 40 ||
        RegExp(r'[\u0000-\u001F\u007F]').hasMatch(text)) {
      return const <String>[];
    }
    out.add(text);
  }
  return List<String>.unmodifiable(out);
}

/// The small grey line on a card.
String labelFor(AssistantAction a, CardState state) => switch (state) {
  CardState.asking => switch (a) {
    RememberAction() => "Should I remember this?",
    ForgetAction() => 'Should I forget this?',
    PatternAction() => 'Should I remember this pattern?',
    DeleteTaskAction() || DeleteLastTaskAction() => 'Should I delete this?',
    ChangeTaskAction() || ChangeHabitAction() => 'Should I change this?',
    CompleteTaskAction() => 'Should I mark this done?',
    CreateGroupAction() => 'Should I add this category?',
    _ => 'Should I add this?',
  },
  CardState.added => switch (a) {
    AddTaskAction(:final timeMinutes) =>
      timeMinutes == null ? 'Task added' : 'Reminder set',
    StartTimerAction() => 'Timer started',
    ChangeTimerAction(:final kind) => switch (kind) {
      'cancel' => 'Timer cancelled',
      'pause' => 'Timer paused',
      'resume' => 'Timer resumed',
      _ => 'Timer changed',
    },
    AddHabitAction() => 'Habit added',
    ChangeHabitAction() => 'Habit changed',
    LogHabitAction() => 'Logged',
    AddMealAction() => 'Meal added',
    AddSpendingAction(:final income) =>
      income ? 'Income added' : 'Spending added',
    AddWishAction() => 'Added to your wishlist',
    WishMoneyAction(:final back) =>
      back ? 'Money taken back' : 'Money set aside',
    RememberAction() || PatternAction() => "I'll remember",
    ForgetAction() => 'Forgotten',
    CompleteTaskAction() => 'Done',
    ChangeTaskAction(
      :final groupName,
      :final day,
      :final timeMinutes,
      :final newTitle,
    ) =>
      groupName != null &&
              groupName.isNotEmpty &&
              day == null &&
              timeMinutes == null &&
              newTitle == null
          ? 'Task moved'
          : 'Task changed',
    CreateGroupAction() => 'Category added',
    DeleteTaskAction() || DeleteLastTaskAction() => 'Task deleted',
  },
  CardState.undone => 'Undone',
  CardState.declined => switch (a) {
    RememberAction() || PatternAction() => 'Not remembered',
    ChangeHabitAction() => 'Not changed',
    DeleteTaskAction() || DeleteLastTaskAction() => 'Kept',
    ChangeTaskAction() || CompleteTaskAction() => 'Not changed',
    CreateGroupAction() => 'Not added',
    _ => 'Not added',
  },
};

/// The title and the second line of a card, from the action alone.
(String, String) describe(
  AssistantAction a, {
  required String today,
  required String currency,
}) => switch (a) {
  AddTaskAction(
    :final title,
    :final day,
    :final timeMinutes,
    :final leadMinutes,
    :final repeat,
    :final groupName,
  ) =>
    (
      title,
      [
        dayLabel(day, today),
        if (timeMinutes != null) clockText(timeMinutes),
        if (groupName != null && groupName.isNotEmpty) groupName,
        ?_repeatText(repeat, day),
        // The usual 10 minutes needs no words.
        if (timeMinutes != null && leadMinutes > 10) _leadText(leadMinutes),
      ].join(', '),
    ),
  StartTimerAction(:final name, :final seconds) => (
    name.isEmpty ? 'Timer' : name,
    timerLeftWords(Duration(seconds: seconds)),
  ),
  ChangeTimerAction(:final name, :final kind, :final seconds) => (
    name.isEmpty ? 'Timer' : name,
    switch (kind) {
      'cancel' => 'Cancelled',
      'pause' => 'Paused',
      'resume' => 'Resumed',
      _ => '+${timerLeftWords(Duration(seconds: seconds))}',
    },
  ),
  AddHabitAction(
    :final name,
    :final kind,
    :final goal,
    :final unit,
    :final weekdays,
    :final reminderMinutes,
    :final everyMinutes,
    :final untilMinutes,
    :final atMost,
  ) =>
    (
      name,
      () {
        final String? reminder = habitReminderText(
          reminderMinutes,
          everyMinutes,
          untilMinutes,
        );
        final String timeSuffix = reminder == null ? '' : ', $reminder';
        final String days = _habitDaysText(weekdays);
        return switch (kind) {
          'count' =>
            '${atMost ? 'At most' : 'Goal'} ${goal ?? 1} $unit$timeSuffix'
                .trim(),
          'steps' => 'Steps$timeSuffix',
          _ => 'Check off $days$timeSuffix',
        };
      }(),
    ),
  LogHabitAction(:final name, :final amount) => (name, 'Logged $amount'),
  ChangeHabitAction(
    :final name,
    :final unit,
    :final note,
    :final goal,
    :final atMost,
  ) =>
    (
      name,
      [
        if (atMost == true)
          goal == null ? 'At most' : 'At most $goal${_unitSuffix(unit)}'
        else if (goal != null)
          'Goal $goal${_unitSuffix(unit)}'
        else if (atMost == false)
          'No limit',
        if (note != null) note.isEmpty ? 'Note removed' : 'Note: "$note"',
      ].join(', ').ifEmpty('Changed'),
    ),
  CompleteTaskAction(:final title, :final day) => (title, dayLabel(day, today)),
  ChangeTaskAction(
    :final title,
    :final newTitle,
    :final day,
    :final timeMinutes,
    :final leadMinutes,
    :final groupName,
    :final createsGroup,
    :final shownTime,
    :final repeat,
  ) =>
    (
      newTitle ?? title,
      [
        if (groupName != null && groupName.isNotEmpty)
          createsGroup ? 'In $groupName, new category' : 'In $groupName',
        if (day != null) dayLabel(day, today),
        if (timeMinutes != null)
          clockText(timeMinutes)
        else if (day != null && shownTime != null)
          clockText(shownTime),
        if (day != null) ?_repeatText(repeat, day),
        if (leadMinutes != null) _leadText(leadMinutes),
      ].join(', ').ifEmpty('Changed'),
    ),
  CreateGroupAction(:final name) => (name, 'New category'),
  DeleteTaskAction(:final title) => (title, 'Removes the task'),
  DeleteLastTaskAction(:final title) => (title, 'The newest task'),
  AddMealAction(:final mealType, :final lines) => (
    lines.map((l) => l.name).join(', '),
    '${lines.any((l) => l.estimated) ? 'About ' : ''}'
        '${lines.fold<int>(0, (s, l) => s + l.kcal)} kcal'
        '${_proteinDetail(lines)}, $mealType'
        '${lines.any((l) => l.estimated) ? ', estimate' : ''}',
  ),
  AddSpendingAction(
    :final income,
    :final amountMinor,
    :final categoryName,
    :final note,
    currency: final ownCurrency,
  ) =>
    (
      note.isEmpty ? categoryName : note,
      '${formatMinor(amountMinor, ownCurrency)}, '
          '${income ? 'income' : categoryName}',
    ),
  AddWishAction(
    :final name,
    :final priceMinor,
    :final plan,
    :final targetMonth,
    :final monthlyMinor,
  ) =>
    (
      name,
      _wishPlanDetail(
        priceMinor: priceMinor,
        plan: plan,
        targetMonth: targetMonth,
        monthlyMinor: monthlyMinor,
        today: today,
        currency: currency,
      ),
    ),
  WishMoneyAction(:final name, :final amountMinor, :final back) => (
    name,
    '${formatMinor(amountMinor, currency)} ${back ? 'taken back' : 'set aside'}',
  ),
  RememberAction(:final text, :final topic) => (text, topicLabel(topic)),
  ForgetAction(:final text) => (text, 'From memory'),
  PatternAction(:final text) => (text, 'Noticed from your history'),
};

String _wishPlanDetail({
  required int priceMinor,
  required String plan,
  required String? targetMonth,
  required int? monthlyMinor,
  required String today,
  required String currency,
}) {
  final String current = today.length >= 7
      ? today.substring(0, 7)
      : '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';
  final int months;
  final int monthly;
  if (plan == 'time' && targetMonth != null) {
    months = wishMonthsLeft(current, targetMonth);
    monthly = ceilToWholeCurrency((priceMinor + months - 1) ~/ months);
  } else {
    monthly = monthlyMinor ?? priceMinor;
    final int needed = monthly > 0 ? (priceMinor + monthly - 1) ~/ monthly : 1;
    months = needed < 1 ? 1 : needed;
  }
  if (months == 1) return '${formatMinor(monthly, currency)} this month';
  final String ready = wishAddMonths(current, months - 1);
  final p = parseDay('$ready-01');
  final String month = _monthNames[p.month - 1];
  return '${formatMinor(monthly, currency)} a month, by $month ${p.year}';
}

String _unitSuffix(String unit) => unit.isEmpty ? '' : ' $unit';

String _proteinDetail(List<MealLine> lines) {
  final double protein = lines.fold<double>(
    0,
    (double sum, MealLine line) => sum + line.protein,
  );
  return protein >= 0.5 ? ', ${protein.round()} g protein' : '';
}

extension _Fallback on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

String topicLabel(String topic) => switch (topic) {
  'routine' => 'Routine',
  'food' => 'Food',
  'money' => 'Money',
  _ => 'How to talk to you',
};

String _habitDaysText(List<int> weekdays) {
  final Set<int> days = weekdays.toSet();
  const List<int> all = <int>[0, 1, 2, 3, 4, 5, 6];
  const List<int> workdays = <int>[0, 1, 2, 3, 4];
  const List<String> names = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];
  if (days.length == 7 && all.every(days.contains)) {
    return 'each day';
  }
  if (days.length == 5 && workdays.every(days.contains)) {
    return 'on weekdays';
  }
  final List<int> sorted = days.toList()..sort();
  final List<String> labels = <String>[
    for (final int d in sorted)
      if (d >= 0 && d < 7) names[d],
  ];
  if (labels.isEmpty) return 'each day';
  if (labels.length == 1) return labels.first;
  if (labels.length == 2) return '${labels[0]} and ${labels[1]}';
  return '${labels.sublist(0, labels.length - 1).join(', ')} and ${labels.last}';
}

/// "Today", "Tomorrow" or "Wed 24 Dec".
String dayLabel(String day, String today) {
  if (day == today) return 'Today';
  if (day == addDays(today, 1)) return 'Tomorrow';
  final p = parseDay(day);
  final d = DateTime.utc(p.year, p.month, p.day);
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${names[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
}

/// How a task repeats, as a card says it; null when it does not.
String? _repeatText(String repeat, String day) => switch (repeat) {
  'day' => 'every day',
  'weekday' => 'weekdays',
  'week' => 'every ${weekdayName(day)}',
  _ => null,
};

String _leadText(int minutes) => switch (minutes) {
  0 => 'reminder at the start',
  60 => 'reminder 1 hour before',
  > 60 when minutes % 60 == 0 => 'reminder ${minutes ~/ 60} hours before',
  _ => 'reminder $minutes min before',
};

String weekdayName(String day) {
  const names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return names[weekdayOf(day)];
}

/// The month names as they are read out.
const List<String> _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Every real `yyyy-MM-dd` date in [text] as "Thursday, 24 December", with the
/// year added when it is not [todayYear]'s (the year of the day key [today]).
///
/// A date that does not exist (2026-13-40) or digits joined to other digits or
/// letters (a phone number, an id) is left exactly as it is.
String readableDates(String text, String today) {
  if (today.length < 4) return text;
  final thisYear = today.substring(0, 4);
  return text.replaceAllMapped(
    RegExp(r'(?<![\w-])(\d{4})-(\d{2})-(\d{2})(?![\w-])'),
    (match) {
      final raw = match.group(0)!;
      final key = raw;
      if (!isValidDayKey(key)) return raw;
      final year = match.group(1)!;
      final p = parseDay(key);
      final day = weekdayName(key);
      final month = _monthNames[p.month - 1];
      return year == thisYear
          ? '$day, ${p.day} $month'
          : '$day, ${p.day} $month $year';
    },
  );
}

/// Every 24-hour time in [text] as the app says it: "13:00" becomes
/// "1:00 pm".
///
/// Left alone: text that already says am or pm, a score or a ratio such as
/// "16:9", a duration that counts seconds ("01:20:30"), a time with seconds
/// ("13:00:15"), and digits inside a longer number ("v113:00").
String readableClock(String text) {
  return text.replaceAllMapped(
    RegExp(r'(?<![\w:.])(\d{1,2}):(\d{2})(?![\w:]|\.\d)'),
    (match) {
      final int hour = int.parse(match.group(1)!);
      final int minute = int.parse(match.group(2)!);
      if (hour > 23) return match.group(0)!;
      final int after = match.end;
      if (after < text.length) {
        final String rest = text.substring(after);
        if (RegExp(
          r'^\s*(?:a\.?\s?m\.?|p\.?\s?m\.?)',
          caseSensitive: false,
        ).hasMatch(rest)) {
          return match.group(0)!;
        }
      }
      return clockText(hour * 60 + minute);
    },
  );
}

/// Money as the Money screen writes it: "Rs 1,450" or "Rs 12.50".
String formatMinor(int minor, String currency) {
  final negative = minor < 0;
  final abs = minor.abs();
  final major = abs ~/ 100;
  final rest = abs % 100;
  final grouped = major.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ',',
  );
  final amount = rest == 0
      ? grouped
      : '$grouped.${rest.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}$currency $amount';
}

/// The chat row kind for a card, as the chat table stores it.
String cardRowKind(CardKind kind) => kind.name;

/// Chat rows to screen entries. [canUndo] says whether this session still
/// holds the Undo data for a card, which is never true after a restart.
List<ChatEntry> entriesFrom(
  List<ChatMessage> rows, {
  required bool Function(String id) canUndo,
}) {
  final canFixById = <String, bool>{};
  String? currentUserId;
  var currentFixable = false;
  void finishTurn() {
    final id = currentUserId;
    if (id != null) canFixById[id] = currentFixable;
  }

  for (final row in rows) {
    if (row.who == 'me') {
      finishTurn();
      currentUserId = row.id;
      final payload = _decodeMap(row.payload);
      currentFixable =
          payload?['heard'] == true && payload?[turnCutKey] != true;
      continue;
    }
    if (currentUserId != null && row.who == 'card') {
      final p = CardPayload.fromJson(_decodeMap(row.payload));
      if (p != null && p.state == CardState.added && !canUndo(row.id)) {
        currentFixable = false;
      }
    }
  }
  finishTurn();

  final out = <ChatEntry>[];
  for (final row in rows) {
    final entry = _entryFor(row, canUndo, canFixById[row.id] ?? false);
    if (entry != null) out.add(entry);
  }
  return out;
}

ChatEntry? _entryFor(
  ChatMessage row,
  bool Function(String) canUndo,
  bool canFix,
) {
  final body = row.body ?? '';
  final payload = _decodeMap(row.payload);
  switch (row.who) {
    case 'me':
      return UserEntry(
        id: row.id,
        text: body,
        marks: _marks(payload?['marks'], body.length),
        heard: payload?['heard'] == true,
        canFix: canFix,
      );
    case 'text' || 'aurora':
      return TextEntry(
        id: row.id,
        text: body,
        action: _textAction(payload?['action']),
        list: payload?['list'] == null
            ? null
            : TalkList.fromJson(payload!['list']),
      );
    case 'card':
      final p = CardPayload.fromJson(payload);
      if (p == null) return null;
      final added = p.state == CardState.added;
      final timer =
          p.action is StartTimerAction || p.action is ChangeTimerAction;
      return CardEntry(
        id: row.id,
        kind: p.kind,
        state: p.state,
        label: p.label,
        title: p.title,
        detail: p.detail,
        targetId: p.target,
        canUndo: added && canUndo(row.id),
        canEdit: added && p.target != null && !timer,
        isTimer: timer,
      );
  }
  return null;
}

Map<String, Object?>? _decodeMap(String? text) {
  if (text == null) return null;
  try {
    final v = jsonDecode(text);
    return v is Map ? Map<String, Object?>.from(v) : null;
  } on FormatException {
    return null;
  }
}

List<TextMark> _marks(Object? raw, int length) {
  if (raw is! List) return const [];
  final out = <TextMark>[];
  var last = 0;
  for (final e in raw) {
    if (e is! Map) return const [];
    final s = e['s'];
    final en = e['e'];
    final k = e['k'];
    if (s is! int || en is! int || s < last || en <= s || en > length) {
      return const [];
    }
    final kind = switch (k) {
      'title' => MarkKind.title,
      'time' => MarkKind.time,
      'amount' => MarkKind.amount,
      'money' => MarkKind.money,
      _ => null,
    };
    if (kind == null) return const [];
    out.add(TextMark(s, en, kind));
    last = en;
  }
  return out;
}

TextAction? _textAction(Object? raw) => switch (raw) {
  'openCamera' => TextAction.openCamera,
  'openKeys' => TextAction.openKeys,
  'openMemory' => TextAction.openMemory,
  _ => null,
};

/// Set on a heard message when part of its answer was deleted, or when the
/// answer of a deleted message now follows it. Correcting it would no longer
/// take back exactly what it added, so it can't be corrected any more.
const String turnCutKey = 'cut';

/// The JSON for a user row's marks.
Map<String, Object?> marksPayload(List<TextMark> marks, {bool heard = false}) =>
    {
      'v': payloadVersion,
      if (heard) 'heard': true,
      'marks': [
        for (final m in marks) {'s': m.start, 'e': m.end, 'k': m.kind.name},
      ],
    };
