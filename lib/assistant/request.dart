/// What may leave the phone with a request to an AI service, and only that:
/// the words, today, the time zone, open tasks for the next 7 days (at most
/// 30 titles), category and habit names, the facts the request needs, and
/// money or food only when the question is about them.
library;

import 'package:aurora/assistant/cards.dart';
import 'package:aurora/assistant/matching.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/data/data.dart' hide MealItem;

final RegExp _moneyWords = RegExp(
  r'\b(money|spent|spend|spending|budget|cost|costs|paid|pay|income|salary|'
  r'earn|earned|rs|rupees?|dollars?|price|bills?|how much)\b',
  caseSensitive: false,
);

final RegExp _foodWords = RegExp(
  r'\b(food|eat|ate|eaten|meals?|kcal|calories?|lunch|dinner|breakfast|'
  r'snack|hungry|protein|carbs?|fat)\b',
  caseSensitive: false,
);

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

  Future<AiRequest> build(String text) async {
    final today = ctx.today();
    final horizon = addDays(today, 7);
    final currency = await settings.getString(SettingKeys.currency) ?? 'Rs';
    final zone = await settings.getString(SettingKeys.timeZone) ?? '';
    final aboutMoney = _moneyWords.hasMatch(text);
    final aboutFood = _foodWords.hasMatch(text);

    final open = (await openTasks(db, tasks, today))
        .where((o) => o.day.compareTo(horizon) <= 0)
        .take(30)
        .map(
          (o) => o.task.timeMinutes == null
              ? '${o.task.title} (${o.day})'
              : '${o.task.title} (${o.day}, ${clockText(o.task.timeMinutes!)})',
        )
        .toList();

    final habits = [
      for (final h in (await db.select(db.habits).get()).take(20)) h.name,
    ];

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

    final foodToday = aboutFood ? await _foodToday(today) : <String>[];

    return AiRequest(
      text: text,
      today: DateTime.parse(today),
      timeZone: zone.isEmpty ? ctx.zoneName : zone,
      currency: currency,
      memoryFacts: [for (final f in facts) f.content],
      data: AiAppData(
        tasks: open,
        habits: habits,
        foodToday: foodToday,
        spendingThisMonth: spending,
      ),
    );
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
