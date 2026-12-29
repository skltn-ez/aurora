/// Reads an action back from its chat payload. Anything that cannot be read,
/// or is not a version this build knows, gives null and is ignored.
library;

import 'package:aurora/assistant/actions.dart';
import 'package:aurora/data/data.dart' hide MealItem;

/// Reads one action back from a payload. Null when it cannot be read.
AssistantAction? actionFromJson(Object? raw) {
  if (raw is! Map) return null;
  final m = Map<String, Object?>.from(raw);
  try {
    return switch (m['t']) {
      'addTask' => AddTaskAction(
        title: _str(m, 'title', 200),
        day: _day(m, 'day'),
        timeMinutes: _intOrNull(m, 'time', 0, 1439),
        leadMinutes: _int(m, 'lead', 0, maxLeadMinutes),
        repeat: _choice(m, 'repeat', const ['', 'day', 'weekday', 'week']),
        groupId: _strOrNull(m, 'groupId', 80),
        groupName: _strOrNull(m, 'groupName', 20),
      ),
      'startTimer' => StartTimerAction(
        seconds: _int(m, 'seconds', 1, maxTimerSeconds),
        name: _str(m, 'name', 60, allowEmpty: true),
        fromUtc: _millisOrNull(m, 'from'),
      ),
      'changeTimer' => ChangeTimerAction(
        timerId: _str(m, 'id', 80),
        kind: _choice(m, 'kind', const [
          'cancel',
          'pause',
          'resume',
          'addTime',
        ]),
        name: _str(m, 'name', 60, allowEmpty: true),
        seconds: _int(m, 'seconds', 0, maxTimerSeconds),
      ),
      'addHabit' => AddHabitAction(
        name: _str(m, 'name', 120),
        kind: _choice(m, 'kind', const ['check', 'count', 'steps']),
        weekdays: _weekdays(m['weekdays']),
        goal: _intOrNull(m, 'goal', 0, 100000),
        unit: _str(m, 'unit', 20, allowEmpty: true),
        reminderMinutes: _intOrNull(m, 'reminder', 0, 1439),
        everyMinutes: _zeroToNull(_intOrNull(m, 'every', 0, 1440)),
        untilMinutes: _zeroToNull(_intOrNull(m, 'until', 0, 1439)),
        // Cards saved before limits and notes have neither field.
        note: m['note'] is String ? _str(m, 'note', 200, allowEmpty: true) : '',
        atMost: m['atMost'] == true,
      ),
      'changeHabit' => ChangeHabitAction(
        habitId: _str(m, 'id', 80),
        name: _str(m, 'name', 120),
        unit: m['unit'] is String ? _str(m, 'unit', 20, allowEmpty: true) : '',
        note: _strOrNull(m, 'note', 200, allowEmpty: true),
        goal: _intOrNull(m, 'goal', 0, 100000),
        atMost: m['atMost'] is bool ? m['atMost']! as bool : null,
      ),
      'logHabit' => LogHabitAction(
        habitId: _str(m, 'id', 80),
        name: _str(m, 'name', 120),
        amount: _int(m, 'amount', 1, 100000),
      ),
      'complete' => CompleteTaskAction(
        taskId: _str(m, 'id', 80),
        title: _str(m, 'title', 200),
        day: _day(m, 'day'),
      ),
      'change' => ChangeTaskAction(
        taskId: _str(m, 'id', 80),
        title: _str(m, 'title', 200),
        newTitle: _strOrNull(m, 'newTitle', 200),
        day: m['day'] == null ? null : _day(m, 'day'),
        timeMinutes: _intOrNull(m, 'time', 0, 1439),
        leadMinutes: _intOrNull(m, 'lead', 0, maxLeadMinutes),
        // Cards saved before groups could be changed have neither field.
        groupName: _strOrNull(m, 'groupName', 20),
        createsGroup: m['createsGroup'] == true,
        shownTime: _intOrNull(m, 'shownTime', 0, 1439),
        repeat: m['repeat'] is String ? m['repeat']! as String : '',
      ),
      'createGroup' => CreateGroupAction(name: _str(m, 'name', kGroupNameMax)),
      'addWish' => _addWish(m),
      'wishMoney' => WishMoneyAction(
        wishId: _str(m, 'id', 80),
        name: _str(m, 'name', 60),
        amountMinor: _int(m, 'amount', 1, 1000000000000),
        back: _bool(m, 'back'),
        clamped: m['clamped'] == true,
      ),
      'delete' => DeleteTaskAction(
        taskId: _str(m, 'id', 80),
        title: _str(m, 'title', 200),
      ),
      'deleteLast' => DeleteLastTaskAction(
        taskId: _str(m, 'id', 80),
        title: _str(m, 'title', 200),
      ),
      'meal' => AddMealAction(
        mealType: _choice(m, 'type', const [
          'breakfast',
          'lunch',
          'dinner',
          'snack',
        ]),
        lines: _lines(m['items']),
      ),
      'spend' => AddSpendingAction(
        income: _bool(m, 'income'),
        amountMinor: _int(m, 'minor', 1, 1000000000000),
        categoryName: _str(m, 'category', 80),
        categoryId: _strOrNull(m, 'categoryId', 80),
        note: _str(m, 'note', 140, allowEmpty: true),
        day: _day(m, 'day'),
        currency: _str(m, 'currency', 4),
      ),
      'remember' => RememberAction(
        text: _str(m, 'text', MemoryRepository.maxTextLength),
        topic: _choice(m, 'topic', const ['routine', 'food', 'money', 'talk']),
      ),
      'forget' => ForgetAction(
        factId: _str(m, 'id', 80),
        text: _str(m, 'text', 200),
      ),
      'pattern' => PatternAction(
        proposalId: _str(m, 'proposal', 80),
        text: _str(m, 'text', 200),
      ),
      _ => null,
    };
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

AddWishAction _addWish(Map<String, Object?> m) {
  final String plan = _choice(m, 'plan', const ['time', 'amount']);
  final String? month = _strOrNull(m, 'target', 7);
  final int? monthly = _intOrNull(m, 'monthly', 1, 1000000000000);
  if (plan == 'time') {
    if (month == null || !RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(month)) {
      throw const FormatException('month');
    }
  } else if (monthly == null) {
    throw const FormatException('monthly');
  }
  return AddWishAction(
    name: _str(m, 'name', 60),
    priceMinor: _int(m, 'price', 1, 1000000000000),
    plan: plan,
    targetMonth: plan == 'time' ? month : null,
    monthlyMinor: plan == 'amount' ? monthly : null,
  );
}

String _str(
  Map<String, Object?> m,
  String k,
  int max, {
  bool allowEmpty = false,
}) {
  final v = m[k];
  if (v is! String) throw const FormatException('text');
  final t = v.trim();
  if (t.length > max || (!allowEmpty && t.isEmpty)) {
    throw const FormatException('text');
  }
  return t;
}

String? _strOrNull(
  Map<String, Object?> m,
  String k,
  int max, {
  bool allowEmpty = false,
}) => m[k] == null ? null : _str(m, k, max, allowEmpty: allowEmpty);

String _day(Map<String, Object?> m, String k) {
  final v = _str(m, k, 10);
  if (!isValidDayKey(v)) throw const FormatException('day');
  return v;
}

int? _intOrNull(Map<String, Object?> m, String k, int min, int max) {
  final v = m[k];
  if (v == null) return null;
  if (v is! num || v != v.roundToDouble()) throw const FormatException('int');
  final i = v.toInt();
  if (i < min || i > max) throw const FormatException('range');
  return i;
}

int? _zeroToNull(int? value) => value == 0 ? null : value;

int _int(Map<String, Object?> m, String k, int min, int max) =>
    _intOrNull(m, k, min, max) ?? (throw const FormatException('missing'));

DateTime? _millisOrNull(Map<String, Object?> m, String k) {
  final int? ms = _intOrNull(m, k, 0, 4102444800000);
  return ms == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
}

bool _bool(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v is! bool) throw const FormatException('bool');
  return v;
}

String _choice(Map<String, Object?> m, String k, List<String> allowed) {
  final v = m[k];
  if (v is! String || !allowed.contains(v)) {
    throw const FormatException('choice');
  }
  return v;
}

List<int> _weekdays(Object? raw) {
  if (raw is! List) throw const FormatException('weekdays');
  final out = <int>[];
  for (final d in raw) {
    if (d is! int || d < 0 || d > 6) throw const FormatException('weekday');
    out.add(d);
  }
  if (out.isEmpty) throw const FormatException('weekdays');
  return out;
}

List<MealLine> _lines(Object? raw) {
  if (raw is! List || raw.isEmpty || raw.length > 20) {
    throw const FormatException('items');
  }
  return [
    for (final e in raw)
      if (e is Map)
        MealLine(
          name: _str(Map<String, Object?>.from(e), 'name', 120),
          kcal: _int(Map<String, Object?>.from(e), 'kcal', 0, 20000),
          protein: _num(e, 'p'),
          carbs: _num(e, 'c'),
          fat: _num(e, 'f'),
          estimated: e['est'] == true,
        )
      else
        throw const FormatException('item'),
  ];
}

double _num(Map<dynamic, dynamic> m, String k) {
  final v = m[k];
  if (v is! num || v < 0 || v > 100000) throw const FormatException('num');
  return v.toDouble();
}
