/// Up to three things the user could say now. They fit the time of day and
/// what is still missing today, and none is longer than 40 characters.
library;

import 'package:aurora/data/data.dart' hide MealItem;
import 'package:drift/drift.dart';

const int maxHintLength = 40;

class HintSource {
  HintSource({required this.db, required this.ctx, required this.tasks});

  final AuroraDatabase db;
  final AppClock ctx;
  final TaskRepository tasks;

  Future<List<String>> compute() async {
    final today = ctx.today();
    final hour = ctx.now().hour;
    final tasksToday = (await tasks.occurrencesBetween(today, today)).length;
    final meals = await (db.select(
      db.meals,
    )..where((m) => m.day.equals(today))).get();
    final habits = await db.select(db.habits).get();
    final habitEntries = await (db.select(
      db.habitEntries,
    )..where((e) => e.day.equals(today))).get();
    final monthStart = '${today.substring(0, 7)}-01';
    final spends =
        await (db.select(db.transactions)..where(
              (t) =>
                  t.day.isBiggerThanValue(monthStart) |
                  t.day.equals(monthStart),
            ))
            .get();

    final candidates = <(bool, String)>[
      (tasksToday == 0, 'Plan something for today'),
      (hour >= 5 && hour < 11 && meals.isEmpty, 'Log your breakfast'),
      (hour >= 11 && hour < 15 && meals.isEmpty, 'Log your lunch'),
      (hour >= 17 && hour < 22 && meals.isEmpty, 'Log your dinner'),
      (
        habits.isNotEmpty && habitEntries.isEmpty,
        'Check off a habit for today',
      ),
      (spends.isEmpty, 'Note something you spent'),
      (hour >= 21 || hour < 5, 'Plan tomorrow'),
      (true, 'Remind me to call mum at 6'),
    ];
    final out = <String>[];
    for (final (wanted, text) in candidates) {
      if (!wanted || text.length > maxHintLength) continue;
      out.add(text);
      if (out.length == 3) break;
    }
    return out;
  }
}
