/// What happened on earlier days, gathered for the AI and the built-in
/// answers: habit history, days with tasks, food and spending, and a reader
/// for "was I consistent" questions.
library;

import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart';

const String _monthSrc =
    'jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|'
    'jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|'
    'dec(?:ember)?';

const String _weekdaySrc =
    'monday|tuesday|wednesday|thursday|friday|saturday|sunday|'
    'mon|tues|tue|wed|thurs|thur|thu|fri|sat|sun';

final RegExp _date = RegExp(
  '(?:\\b\\d{1,2}(?:st|nd|rd|th)?\\s+(?:of\\s+)?(?:$_monthSrc)\\b|'
  '\\b(?:$_monthSrc)\\s+\\d{1,2}(?:st|nd|rd|th)?\\b|'
  '\\b\\d{1,2}(?:st|nd|rd|th)\\b)',
  caseSensitive: false,
);

/// Long enough for 14 days of any habit, so days are cut only in odd cases.
const int _habitLineMax = 600;

final RegExp _asksPast = RegExp(
  r'\byesterday\b'
  r'|\blast\s+(?:night|week|month)\b'
  r'|\bpast\b'
  r'|\bprevious(?:ly)?\b'
  r'|\bearlier\b'
  r'|\b(?:days?|weeks?)\s+ago\b'
  r'|\bthis\s+(?:week|month)\b'
  r'|\bso\s+far\b'
  r'|\b(?:history|logs?|logged|records?|consistent|consistency|consistently|'
  r'streaks?|progress|track|tracking|trend|average|summary|recap|review|'
  r'missed|skipped|lately|recently|usually)\b'
  r'|\bdid\s+i\b'
  r"|\bdidn'?t\s+i\b"
  r'|\bhave\s+i\b'
  r'|\bwas\s+i\b'
  r'|\bwere\s+my\b'
  r'|\bhow\s+am\s+i\s+doing\b'
  r'|\bhow\s+did\b'
  r'|\bhow\s+was\b',
  caseSensitive: false,
);

final RegExp _weekdayPast = RegExp(
  '\\b(?:last|on)\\s+(?:$_weekdaySrc)\\b',
  caseSensitive: false,
);

/// A request to save or change something: "log 2 glasses", "remind me on
/// Friday". Its words can look like a question about the past.
final RegExp _command = RegExp(
  r'^(?:(?:please|can you|could you|hey|aurora)[\s,]+)*'
  r'(?:remind|add|set|schedule|create|make|log|track|record|start|move|'
  r'change|delete|remove|cancel|mark|tick|save|put)\b',
);
final RegExp _asksAnyway = RegExp(
  r'\b(?:how|what|when|which|did i|have i|was i)\b',
);

final RegExp _eachDay = RegExp(r'\b(?:each|every)\s+day\b');
final RegExp _didHave = RegExp(r'\b(?:did|have)\b');
final RegExp _monthWord = RegExp(r'\bmonths?\b');
final RegExp _weeksAgo = RegExp(r'\bweeks?\s+ago\b');

String _clip(String value, int max) {
  final String trimmed = value.trim();
  return trimmed.length <= max
      ? trimmed
      : trimmed.substring(0, max).trimRight();
}

String _shortDayOf(String day) {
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

int _doneSteps(HabitEntry? entry) {
  final csv = entry?.doneSteps;
  if (csv == null || csv.isEmpty) return 0;
  return csv.split(',').where((s) => s.isNotEmpty).length;
}

/// Earlier days for Aurora's Talk answers and AI requests.
class PastDays {
  PastDays({
    required this.db,
    required this.ctx,
    required this.tasks,
    required this.money,
  });

  final AuroraDatabase db;
  final AppClock ctx;
  final TaskRepository tasks;
  final MoneyRepository money;

  /// True when [text] asks about a past day, a range of past days, a streak
  /// or how consistent the user has been.
  bool asksAboutPast(String text) {
    final String low = text.toLowerCase().replaceAll('\u2019', "'").trim();
    if (_command.hasMatch(low) && !_asksAnyway.hasMatch(low)) return false;
    if (_asksPast.hasMatch(low)) return true;
    if (_date.hasMatch(low)) return true;
    if (_weekdayPast.hasMatch(low)) return true;
    return _eachDay.hasMatch(low) && _didHave.hasMatch(low);
  }

  /// True when [text] reaches back a month: it says "month", "weeks ago" or
  /// names a date.
  bool spansMonth(String text) {
    final String low = text.toLowerCase();
    return _monthWord.hasMatch(low) ||
        _weeksAgo.hasMatch(low) ||
        _date.hasMatch(low);
  }

  /// The first day a habit existed: the earlier of its creation day and its
  /// first saved entry. Null when neither is known.
  String? beginDay(Habit habit, Iterable<HabitEntry> entries) {
    final String? created = HabitRepository(db, ctx).createdDay(habit);
    String? first;
    for (final e in entries) {
      if (first == null || e.day.compareTo(first) < 0) first = e.day;
    }
    if (created == null) return first;
    if (first == null) return created;
    return created.compareTo(first) <= 0 ? created : first;
  }

  /// Kept and planned days for [habit] over [fromDay]..[toDay], inclusive.
  /// Days before [beganDay] and days off its weekdays are not planned.
  ({int kept, int planned}) countDays({
    required Habit habit,
    required int stepCount,
    required Map<String, HabitEntry> entriesByDay,
    required String? beganDay,
    required String fromDay,
    required String toDay,
  }) {
    final Set<int> plannedWeekdays = parseWeekdays(habit.weekdays);
    var kept = 0;
    var planned = 0;
    var day = fromDay;
    while (day.compareTo(toDay) <= 0) {
      final bool afterBegin = beganDay == null || day.compareTo(beganDay) >= 0;
      if (afterBegin && plannedWeekdays.contains(weekdayOf(day))) {
        planned++;
        if (HabitRepository.isKept(habit, stepCount, entriesByDay[day])) {
          kept++;
        }
      }
      day = addDays(day, 1);
    }
    return (kept: kept, planned: planned);
  }

  /// One line per habit with its kept days and recent history.
  Future<List<String>> habitLines() async {
    final List<Habit> habits = (await db.select(db.habits).get())
        .take(20)
        .toList();
    if (habits.isEmpty) return const [];
    final String today = ctx.today();
    final String yesterday = addDays(today, -1);
    final List<HabitEntry> allEntries = await db.select(db.habitEntries).get();
    final List<HabitStep> allSteps = await db.select(db.habitSteps).get();
    final Map<String, Map<String, HabitEntry>> byHabit = {};
    for (final e in allEntries) {
      (byHabit[e.habitId] ??= {})[e.day] = e;
    }
    final Map<String, int> steps = {};
    for (final s in allSteps) {
      steps[s.habitId] = (steps[s.habitId] ?? 0) + 1;
    }
    final HabitRepository repo = HabitRepository(db, ctx);
    final List<String> out = <String>[];
    for (final habit in habits) {
      final String name = _clip(habit.name, 60);
      final Map<String, HabitEntry> entries = byHabit[habit.id] ?? const {};
      final String began = beginDay(habit, entries.values) ?? today;
      if (began.compareTo(today) >= 0) {
        out.add('$name: started today, no past days yet');
        continue;
      }
      final int stepCount = steps[habit.id] ?? 0;
      final ({int kept, int planned}) week = countDays(
        habit: habit,
        stepCount: stepCount,
        entriesByDay: entries,
        beganDay: began,
        fromDay: addDays(today, -7),
        toDay: yesterday,
      );
      final ({int kept, int planned}) month = countDays(
        habit: habit,
        stepCount: stepCount,
        entriesByDay: entries,
        beganDay: began,
        fromDay: addDays(today, -28),
        toDay: yesterday,
      );
      final int streak = await repo.streak(habit.id);
      final String base =
          '$name: kept ${week.kept} of ${week.planned} planned days in the '
          'last 7, ${month.kept} of ${month.planned} in the last 28, '
          'streak $streak.';
      final List<String> days = <String>[];
      for (var i = 1; i <= 14; i++) {
        final String day = addDays(today, -i);
        if (day.compareTo(began) < 0) continue;
        final HabitEntry? entry = entries[day];
        final bool planned = parseWeekdays(habit.weekdays)
            .contains(weekdayOf(day));
        if (!planned && entry == null) continue;
        days.add(_habitDay(habit, stepCount, entry, day));
      }
      if (days.isEmpty) {
        out.add(base);
        continue;
      }
      final StringBuffer line = StringBuffer('$base By day: ');
      var first = true;
      for (final String dayText in days) {
        final String joined = first ? dayText : ', $dayText';
        if (line.length + joined.length > _habitLineMax) break;
        line.write(joined);
        first = false;
      }
      final String complete = first ? base : line.toString();
      out.add(complete);
    }
    return out;
  }

  String _habitDay(Habit habit, int stepCount, HabitEntry? entry, String day) {
    final String label = _shortDayOf(day);
    final bool kept = HabitRepository.isKept(habit, stepCount, entry);
    if (HabitRepository.isLimit(habit)) {
      final int value = entry?.value ?? 0;
      final int limit = habit.goal ?? 0;
      return '$label $value, limit $limit, ${kept ? 'kept' : 'over'}';
    }
    switch (habit.kind) {
      case 'steps':
        final int done = _doneSteps(entry);
        return '$label $done of $stepCount steps${kept ? ' kept' : ''}';
      case 'count':
        if (entry == null || entry.value == 0) return '$label none';
        final int goal = habit.goal ?? 0;
        return '$label ${entry.value} of $goal${kept ? ' kept' : ''}';
      default:
        return '$label ${entry != null && entry.value > 0 ? 'done' : 'missed'}';
    }
  }

  /// Which days [dayLines] covers, so a day outside them is never taken for
  /// an empty one.
  String coverLine(int days) {
    final String today = ctx.today();
    return 'These lines cover ${_shortDayOf(addDays(today, -days))} to '
        '${_shortDayOf(addDays(today, -1))}. A day in between without a line '
        'has nothing saved. Older days are not listed here.';
  }

  /// One line per past day, newest first. Days with nothing saved are left
  /// out, except yesterday, which says so.
  Future<List<String>> dayLines(int days) async {
    if (days <= 0) return const [];
    final String today = ctx.today();
    final String from = addDays(today, -days);
    final String to = addDays(today, -1);

    final List<TaskOccurrence> occurrences = await tasks.occurrencesBetween(
      from,
      to,
    );
    final Map<String, List<TaskOccurrence>> occByDay = {};
    for (final o in occurrences) {
      (occByDay[o.day] ??= []).add(o);
    }

    final List<Meal> meals =
        await (db.select(db.meals)..where(
              (m) =>
                  m.day.isBiggerOrEqualValue(from) &
                  m.day.isSmallerOrEqualValue(to),
            ))
            .get();
    final Map<String, List<Meal>> mealsByDay = {};
    for (final m in meals) {
      (mealsByDay[m.day] ??= []).add(m);
    }
    final List<String> mealIds = [for (final m in meals) m.id];
    final List<MealItem> items = mealIds.isEmpty
        ? const <MealItem>[]
        : await (db.select(
            db.mealItems,
          )..where((i) => i.mealId.isIn(mealIds))).get();
    final Map<String, List<MealItem>> itemsByMeal = {};
    for (final i in items) {
      (itemsByMeal[i.mealId] ??= []).add(i);
    }

    final List<MoneyTransaction> expenses =
        await (db.select(db.transactions)..where(
              (t) =>
                  t.kind.equals('expense') &
                  t.day.isBiggerOrEqualValue(from) &
                  t.day.isSmallerOrEqualValue(to),
            ))
            .get();
    final Map<String, List<MoneyTransaction>> expensesByDay = {};
    for (final t in expenses) {
      (expensesByDay[t.day] ??= []).add(t);
    }
    final List<Category> categories = await money.categories();
    final Map<String, String> categoryName = {
      for (final c in categories) c.id: c.name,
    };

    final List<String> out = <String>[];
    for (var i = 1; i <= days; i++) {
      final String day = addDays(today, -i);
      final List<String> parts = <String>[];

      final List<TaskOccurrence> dayOcc =
          occByDay[day] ?? const <TaskOccurrence>[];
      final List<String> doneTitles = [
        for (final o in dayOcc)
          if (o.done) _clip(o.task.title, 50),
      ];
      final List<String> leftTitles = [
        for (final o in dayOcc)
          if (!o.done) _clip(o.task.title, 50),
      ];
      final List<String> taskParts = <String>[
        if (doneTitles.isNotEmpty) 'tasks done: ${_titles(doneTitles)}',
        if (leftTitles.isNotEmpty) 'not done: ${_titles(leftTitles)}',
      ];
      if (taskParts.isNotEmpty) parts.add(taskParts.join('; '));

      final List<Meal> dayMeals = mealsByDay[day] ?? const <Meal>[];
      final List<String> names = <String>[];
      final Set<String> seen = <String>{};
      var kcal = 0.0;
      var protein = 0.0;
      for (final m in dayMeals) {
        for (final item in itemsByMeal[m.id] ?? const <MealItem>[]) {
          kcal += item.kcal * item.servings;
          protein += item.proteinG * item.servings;
          final String name = item.name.trim();
          if (name.isNotEmpty && seen.add(name.toLowerCase())) {
            names.add(name);
          }
        }
      }
      if (names.isNotEmpty) {
        final List<String> shown = names.take(6).toList();
        final int more = names.length - shown.length;
        final String listed = more > 0
            ? '${shown.join(', ')} and $more more'
            : shown.join(', ');
        parts.add(
          'eaten ${kcal.round()} kcal, ${protein.round()} g protein: $listed',
        );
      }

      final List<MoneyTransaction> dayExpenses =
          expensesByDay[day] ?? const <MoneyTransaction>[];
      if (dayExpenses.isNotEmpty) {
        final Map<String, int> byCategory = <String, int>{};
        var total = 0;
        for (final t in dayExpenses) {
          final String cat = t.categoryId == null
              ? 'Other'
              : (categoryName[t.categoryId] ?? 'Other');
          byCategory[cat] = (byCategory[cat] ?? 0) + t.amountMinor;
          total += t.amountMinor;
        }
        final List<MapEntry<String, int>> sorted = byCategory.entries.toList()
          ..sort((a, b) {
            final c = b.value.compareTo(a.value);
            return c != 0 ? c : a.key.compareTo(b.key);
          });
        final List<String> catParts = [];
        for (final e in sorted.take(4)) {
          catParts.add('${e.key} ${await money.cash(e.value)}');
        }
        parts.add('spent ${await money.cash(total)}: ${catParts.join(', ')}');
      }

      final String heading = i == 1
          ? '${_shortDayOf(day)} (yesterday)'
          : _shortDayOf(day);
      if (parts.isEmpty) {
        if (i == 1) out.add('$heading: nothing saved');
        continue;
      }
      var line = '$heading: ${parts.join('; ')}';
      if (line.length > 500) line = line.substring(0, 500).trimRight();
      out.add(line);
    }
    return out;
  }

  String _titles(List<String> titles) {
    final List<String> shown = titles.take(6).toList();
    final int more = titles.length - shown.length;
    if (more > 0) return '${shown.join(', ')} and $more more';
    return shown.join(', ');
  }
}

/// Joins up to six names the way the day answers read, with " and " before
/// the last and " and N more" when more were left out.
String joinNames(List<String> names, {int max = 6}) {
  final List<String> shown = names.take(max).toList();
  final int more = names.length - shown.length;
  if (shown.isEmpty) return '';
  if (more > 0) return '${shown.join(', ')} and $more more';
  if (shown.length == 1) return shown.single;
  return '${shown.sublist(0, shown.length - 1).join(', ')} and ${shown.last}';
}

/// Clips a stored name to a readable length for a line.
String clipName(String value, int max) => _clip(value, max);
