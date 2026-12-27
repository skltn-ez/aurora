/// What may leave the phone with a request to an AI service, and only that:
/// the words, today, the time zone, open tasks for the next 7 days (at most
/// 30 titles), category and habit names, habit history, the facts the request
/// needs, and money or food only when the question is about them. Past days
/// go only when the question is about them.
library;

import 'dart:convert';

import 'package:aurora/assistant/cards.dart';
import 'package:aurora/assistant/habit_state.dart';
import 'package:aurora/assistant/matching.dart';
import 'package:aurora/assistant/past_days.dart';
import 'package:aurora/assistant/timer_state.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/data/data.dart' hide MealItem;
import 'package:drift/drift.dart';

final RegExp _moneyWords = RegExp(
  r'\b(money|spent|spend|spending|budget|cost|costs|paid|pay|income|salary|'
  r'earn|earned|rs|rupees?|dollars?|price|bills?|how much)\b',
  caseSensitive: false,
);

final RegExp _foodWords = RegExp(
  r'\b(food|eat|ate|eaten|meals?|kcal|calories?|lunch|dinner|breakfast|'
  r'snack|hungry|protein|carbs?|fat|intake|diet|nutrition|macros?)\b',
  caseSensitive: false,
);

/// Shown in place of a message that held a secret.
const String privateNote = 'Private text, not saved';

class RequestBuilder {
  RequestBuilder({
    required this.db,
    required this.ctx,
    required this.tasks,
    required this.memory,
    required this.settings,
    required this.money,
  });

  final AuroraDatabase db;
  final AppClock ctx;
  final TaskRepository tasks;
  final MemoryRepository memory;
  final SettingsRepository settings;
  final MoneyRepository money;

  Future<AiRequest> build(String text, {String? replaces}) async {
    final today = ctx.today();
    final horizon = addDays(today, 7);
    final currency = await settings.getString(SettingKeys.currency) ?? 'Rs';
    final zone = await settings.getString(SettingKeys.timeZone) ?? '';
    final aboutMoney = _moneyWords.hasMatch(text);

    final open = (await openTasks(db, tasks, today))
        .where((o) => o.day.compareTo(horizon) <= 0)
        .take(30)
        .map(
          (o) => o.task.timeMinutes == null
              ? '${o.task.title} (${o.day})'
              : '${o.task.title} (${o.day}, ${clockText(o.task.timeMinutes!)})',
        )
        .toList();

    final habitRows = (await db.select(db.habits).get()).take(20).toList();
    final habits = [for (final h in habitRows) h.name];
    final habitLines = await _habitLines(habitRows, today);
    final past = PastDays(db: db, ctx: ctx, tasks: tasks, money: money);
    final habitHistory = await past.habitLines();

    final facts = await memory.factsForRequest(words: text, limit: 5);
    for (final f in facts) {
      await memory.markUsed(f.id);
    }

    final categories = await money.categories();
    final spending = [
      for (final c in categories.where((c) => c.kind == 'expense'))
        'category: ${c.name}',
      if (aboutMoney) ...await _monthSpend(today, currency),
    ];

    final recent = await _recentMessages(text, replaces: replaces);
    final pastTexts = <String>[
      if (past.asksAboutPast(text)) text,
      for (final line in recent)
        if (line.startsWith('User: ') && past.asksAboutPast(line.substring(6)))
          line.substring(6),
    ];
    final reach = pastTexts.any(past.spansMonth) ? 31 : 14;
    final pastDays = pastTexts.isEmpty
        ? const <String>[]
        : [...await past.dayLines(reach), past.coverLine(reach)];
    // "I believe I have set it" belongs to the food talk just before it.
    final aboutFood =
        _foodWords.hasMatch(text) || recent.any(_foodWords.hasMatch);
    final foodToday = aboutFood ? await _foodToday(today) : <String>[];
    final foodGoals = aboutFood ? await _foodGoals(today) : <String>[];
    final timerLines = await _timerLines();
    final wishLines = await _wishLines();

    final groupRows = await (db.select(
      db.taskGroups,
    )..orderBy([(g) => OrderingTerm.asc(g.position)])).get();
    final groupNames = [for (final g in groupRows) g.name];

    return AiRequest(
      text: text,
      today: DateTime.parse(today),
      timeZone: zone.isEmpty ? ctx.zoneName : zone,
      currency: currency,
      memoryFacts: [for (final f in facts) f.content],
      recent: recent,
      now: ctx.now(),
      data: AiAppData(
        tasks: open,
        habits: habits,
        habitLines: habitLines,
        habitHistory: habitHistory,
        pastDays: pastDays,
        foodToday: foodToday,
        foodGoals: foodGoals,
        spendingThisMonth: spending,
        groups: groupNames,
        timerLines: timerLines,
        wishLines: wishLines,
      ),
    );
  }

  Future<List<String>> _wishLines() async {
    final WishRepository wishes = WishRepository(db, ctx, settings);
    final List<String> out = <String>[];
    for (final Wish w in (await wishes.wishes()).take(10)) {
      if (w.doneDay != null) continue;
      final WishPlan plan = await wishes.planForWish(w.id);
      out.add(
        '${w.name}: ${await money.cash(plan.savedMinor)} saved of '
        '${await money.cash(w.priceMinor)}, '
        '${await money.cash(plan.monthlyNeedMinor)} a month, '
        '${await money.cash(plan.leftMinor)} to go',
      );
    }
    return out;
  }

  Future<List<String>> _timerLines() async {
    final DateTime now = ctx.now().toUtc();
    final List<CountdownTimer> all = await TimerRepository(db, ctx).all();
    final List<CountdownTimer> running =
        [
          for (final t in all)
            if (t.phaseAt(now) == TimerPhase.running) t,
        ]..sort((CountdownTimer a, CountdownTimer b) {
          final DateTime ae = a.endsAtUtc ?? now;
          final DateTime be = b.endsAtUtc ?? now;
          return ae.compareTo(be);
        });
    return [for (final t in running.take(5)) timerAiLine(t, now, ctx)];
  }

  Future<List<String>> _recentMessages(String text, {String? replaces}) async {
    final rows = await (db.select(
      db.chatMessages,
    )..orderBy([(m) => OrderingTerm.asc(m.seq)])).get();
    var cutoff = rows.length;
    String? currentId;
    if (replaces != null) {
      cutoff = rows.indexWhere((row) => row.id == replaces);
      if (cutoff < 0) return const [];
    } else {
      for (var i = rows.length - 1; i >= 0; i--) {
        if (rows[i].who == 'me' && rows[i].body == text) {
          currentId = rows[i].id;
          break;
        }
      }
    }

    // A refused secret is stored only as a note. Its whole assistant turn is
    // omitted too, so neither the placeholder nor its reply becomes context.
    final privateTurnIds = <String>{};
    var inPrivateTurn = false;
    for (final row in rows.take(cutoff)) {
      if (row.who == 'me') {
        inPrivateTurn = row.body == privateNote;
      } else if (inPrivateTurn) {
        privateTurnIds.add(row.id);
      }
      if (row.who == 'me' && inPrivateTurn) privateTurnIds.add(row.id);
    }

    final now = ctx.clock().toUtc();
    final candidates = <ChatMessage>[];
    for (final row in rows.take(cutoff)) {
      final at = DateTime.tryParse(row.atUtc)?.toUtc();
      if (at == null ||
          at.isAfter(now) ||
          now.difference(at) > const Duration(minutes: 30) ||
          row.id == currentId) {
        continue;
      }
      candidates.add(row);
    }
    final lastSix = candidates.skip(
      candidates.length > 6 ? candidates.length - 6 : 0,
    );
    final recent = <String>[];
    for (final row in lastSix) {
      if (privateTurnIds.contains(row.id)) continue;
      final String? message = _recentMessageText(row);
      if (message == null || message.isEmpty || secretKindIn(message) != null) {
        continue;
      }
      final who = row.who == 'me' ? 'User: ' : 'Aurora: ';
      recent.add(cleanText('$who$message', 200));
    }
    return recent;
  }

  String? _recentMessageText(ChatMessage row) {
    if (row.who == 'card') {
      final payload = row.payload;
      if (payload == null) return null;
      try {
        final value = jsonDecode(payload);
        final card = CardPayload.fromJson(value);
        if (card == null || card.title.isEmpty) return null;
        return [card.title, if (card.detail.isNotEmpty) card.detail].join('\n');
      } on FormatException {
        return null;
      }
    }
    if (row.who != 'me' && row.who != 'aurora' && row.who != 'text') {
      return null;
    }
    return row.body;
  }

  /// Each habit's state today, one line each (see [habitStateLine]).
  Future<List<String>> _habitLines(List<Habit> rows, String today) async {
    if (rows.isEmpty) return const [];
    final entries = await (db.select(
      db.habitEntries,
    )..where((e) => e.day.equals(today))).get();
    final steps = await db.select(db.habitSteps).get();
    final byHabit = {for (final e in entries) e.habitId: e};
    final weekday = weekdayOf(today);
    return [
      for (final h in rows)
        habitStateLine(
          habit: h,
          entry: byHabit[h.id],
          stepCount: steps.where((s) => s.habitId == h.id).length,
          plannedToday: parseWeekdays(h.weekdays).contains(weekday),
          ctx: ctx,
        ),
    ];
  }

  Future<List<String>> _monthSpend(String today, String currency) async {
    final budget = await money.monthBudget(today.substring(0, 7));
    return [
      for (final c in budget.categories)
        if (c.spentMinor > 0)
          '${c.category.name} spent this month: '
              '${formatMinor(c.spentMinor, currency)}',
    ];
  }

  /// The daily goals from Settings with what was eaten today, one per line.
  Future<List<String>> _foodGoals(String today) async {
    final eaten = await FoodRepository(db, ctx).totalsBetween(today, today);
    final rows = <(String, String, int, String, double)>[
      ('Calories', SettingKeys.kcalGoal, 2100, 'kcal', eaten.kcal),
      ('Protein', SettingKeys.proteinGoalG, 120, 'g', eaten.proteinG),
      ('Carbs', SettingKeys.carbsGoalG, 240, 'g', eaten.carbsG),
      ('Fat', SettingKeys.fatGoalG, 70, 'g', eaten.fatG),
    ];
    final out = <String>[];
    for (final (name, key, fallback, unit, amount) in rows) {
      final goal = await settings.getInt(key, fallback: fallback);
      final now = amount.round();
      out.add(
        now > goal
            ? '$name: goal $goal $unit a day, $now eaten today, '
                  '${now - goal} over'
            : '$name: goal $goal $unit a day, $now eaten today, '
                  '${goal - now} left',
      );
    }
    return out;
  }

  Future<List<String>> _foodToday(String today) async {
    final meals = await (db.select(
      db.meals,
    )..where((m) => m.day.equals(today))).get();
    if (meals.isEmpty) return const [];
    final items = await db.select(db.mealItems).get();
    final ids = {for (final m in meals) m.id};
    return [
      for (final i in items)
        if (ids.contains(i.mealId)) i.name,
    ];
  }
}
