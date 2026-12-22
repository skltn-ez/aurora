part of 'sample_data.dart';

/// The made-up bills, habits, meals and spending.
extension _SampleRows on SampleData {
  Future<void> _addBill({
    required String now,
    required String id,
    required String title,
    required int amountMinor,
    required String dueDay,
    required String taskId,
    required String taskTitle,
    required String? groupId,
  }) async {
    await db
        .into(db.tasks)
        .insert(
          TasksCompanion.insert(
            id: taskId,
            title: taskTitle,
            day: dueDay,
            timeMinutes: const Value(9 * 60),
            timeZone: Value(ctx.zoneName),
            reminderLeadMinutes: const Value(0),
            groupId: Value(groupId),
            source: const Value('sample'),
            createdAtUtc: now,
            updatedAtUtc: now,
          ),
        );
    await db
        .into(db.bills)
        .insert(
          BillsCompanion.insert(
            id: id,
            title: title,
            amountMinor: amountMinor,
            dueDay: dueDay,
            taskId: Value(taskId),
            createdAtUtc: now,
          ),
        );
  }

  Future<void> _addHabits({required String now, required String today}) async {
    // Insights skips the days before a habit was made.
    final made = '${addDays(today, -35)}T06:00:00.000Z';
    Future<void> habit({
      required String id,
      required String name,
      required String kind,
      int? goal,
      String? unit,
      List<String> steps = const [],
    }) async {
      await db
          .into(db.habits)
          .insert(
            HabitsCompanion.insert(
              id: id,
              name: name,
              kind: kind,
              goal: Value(goal),
              unit: Value(unit),
              weekdays: const Value('0,1,2,3,4,5,6'),
              reminderMinutes: const Value(null),
              timeZone: const Value(null),
              auto: const Value(false),
              source: const Value('sample'),
              createdAtUtc: made,
              updatedAtUtc: now,
            ),
          );
      for (var i = 0; i < steps.length; i++) {
        await db
            .into(db.habitSteps)
            .insert(
              HabitStepsCompanion.insert(
                habitId: id,
                position: i,
                body: steps[i],
              ),
            );
      }
    }

    // 5 habits of different kinds.
    await habit(id: 'sample-habit-read', name: 'Read', kind: 'check');
    await habit(
      id: 'sample-habit-water',
      name: 'Drink water',
      kind: 'count',
      goal: 8,
      unit: 'glasses',
    );
    await habit(
      id: 'sample-habit-walk',
      name: 'Walk',
      kind: 'count',
      goal: 30,
      unit: 'minutes',
    );
    await habit(
      id: 'sample-habit-morning',
      name: 'Morning routine',
      kind: 'steps',
      steps: const ['Make the bed', 'Stretch', 'Plan the day'],
    );
    await habit(id: 'sample-habit-meditate', name: 'Meditate', kind: 'check');

    // 35 days of entries with a believable mix of done, partly and missed.
    for (var i = 34; i >= 0; i--) {
      final day = addDays(today, -i);
      final at = '${day}T07:00:00.000Z';
      // Read (check): done most days, missed some.
      if (i % 5 != 0) {
        await _entry('sample-habit-read', day, 1, null, at);
      }
      // Water (count, goal 8): varies.
      final water = i % 6 == 0 ? 3 : (i % 3 == 0 ? 6 : 8);
      await _entry('sample-habit-water', day, water, null, at);
      // Walk (count, goal 30): sometimes 0, sometimes partial, sometimes full.
      if (i % 7 == 0) {
        // missed
      } else {
        final mins = i % 4 == 0 ? 15 : (i % 3 == 0 ? 20 : 30);
        await _entry('sample-habit-walk', day, mins, null, at);
      }
      // Morning routine (steps): mix of all/partial/none.
      if (i % 6 == 0) {
        // missed
      } else if (i % 4 == 0) {
        await _entry('sample-habit-morning', day, 0, '0,1', at); // partial
      } else {
        await _entry('sample-habit-morning', day, 0, '0,1,2', at); // done
      }
      // Meditate (check): every other day pattern.
      if (i % 2 == 0) {
        await _entry('sample-habit-meditate', day, 1, null, at);
      }
    }
  }

  Future<void> _entry(
    String habitId,
    String day,
    int value,
    String? doneSteps,
    String atUtc,
  ) {
    return db
        .into(db.habitEntries)
        .insert(
          HabitEntriesCompanion.insert(
            habitId: habitId,
            day: day,
            value: Value(value),
            doneSteps: Value(doneSteps),
            atUtc: atUtc,
          ),
        );
  }

  Future<void> _addMeals({required String now, required String today}) async {
    const breakfasts = [
      _MealSpec('Breakfast', [
        _ItemSpec('Eggs', 140, 12, 1, 10),
        _ItemSpec('Tea', 30, 1, 5, 1),
      ]),
      _MealSpec('Breakfast', [
        _ItemSpec('Chapati', 220, 6, 40, 3),
        _ItemSpec('Yogurt', 100, 6, 8, 3),
      ]),
      _MealSpec('Breakfast', [
        _ItemSpec('Banana', 105, 1, 27, 0),
        _ItemSpec('Tea', 30, 1, 5, 1),
      ]),
    ];
    const lunches = [
      _MealSpec('Lunch', [_ItemSpec('Dal bhat', 550, 18, 95, 10)]),
      _MealSpec('Lunch', [
        _ItemSpec('Chicken curry', 420, 32, 12, 28),
        _ItemSpec('Chapati', 220, 6, 40, 3),
      ]),
      _MealSpec('Lunch', [_ItemSpec('Momo', 480, 20, 55, 18)]),
    ];
    const dinners = [
      _MealSpec('Dinner', [_ItemSpec('Dal bhat', 500, 16, 90, 9)]),
      _MealSpec('Dinner', [
        _ItemSpec('Chicken curry', 380, 30, 10, 24),
        _ItemSpec('Chapati', 180, 5, 35, 2),
      ]),
      _MealSpec('Dinner', [
        _ItemSpec('Eggs', 140, 12, 1, 10),
        _ItemSpec('Chapati', 220, 6, 40, 3),
      ]),
    ];
    const snack = _MealSpec('Snack', [
      _ItemSpec('Banana', 105, 1, 27, 0),
      _ItemSpec('Yogurt', 100, 6, 8, 3),
    ]);

    var mealNo = 0;
    for (var i = 20; i >= 0; i--) {
      final day = addDays(today, -i);
      final plans = <_MealSpec>[
        breakfasts[(20 - i) % breakfasts.length],
        lunches[(20 - i) % lunches.length],
        dinners[(20 - i) % dinners.length],
      ];
      if ((20 - i) % 3 == 0) plans.add(snack); // 2-4 meals/day
      final count = (20 - i) % 5 == 0 ? 2 : plans.length;
      for (var m = 0; m < count; m++) {
        final spec = plans[m];
        final mealId = 'sample-meal-${mealNo.toString().padLeft(2, '0')}';
        mealNo++;
        await db
            .into(db.meals)
            .insert(
              MealsCompanion.insert(
                id: mealId,
                day: day,
                mealType: Value(spec.type),
                source: const Value('sample'),
                createdAtUtc: '${day}T0${m + 6}:00:00.000Z',
                updatedAtUtc: '${day}T0${m + 6}:00:00.000Z',
              ),
            );
        for (var j = 0; j < spec.items.length; j++) {
          final it = spec.items[j];
          await db
              .into(db.mealItems)
              .insert(
                MealItemsCompanion.insert(
                  id: '$mealId-item-$j',
                  mealId: mealId,
                  name: it.name,
                  kcal: Value(it.kcal),
                  proteinG: Value(it.proteinG),
                  carbsG: Value(it.carbsG),
                  fatG: Value(it.fatG),
                  servings: const Value(1),
                ),
              );
        }
      }
    }
  }

  Future<void> _addMoney({required String now, required String today}) async {
    final cats = await db.select(db.categories).get();
    final existing = cats.map((c) => c.id).toSet();
    String? cat(String id) => existing.contains(id) ? id : null;
    final salaryCat =
        cat('salary') ?? cat('side') ?? cat('gift') ?? cat('other');
    // Three out of four days, 45 in all.
    var n = 0;
    for (var i = 59; i >= 0; i--) {
      if (i % 4 == 3) continue;
      final day = addDays(today, -i);
      final (note, category, amount) = _spending[n % _spending.length];
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: 'sample-tx-${n.toString().padLeft(2, '0')}',
              day: day,
              kind: 'expense',
              amountMinor: amount,
              categoryId: Value(cat(category)),
              note: Value(note),
              source: const Value('sample'),
              createdAtUtc: '${day}T12:00:00.000Z',
            ),
          );
      n++;
    }
    for (var s = 0; s < 2; s++) {
      final day = addDays(today, -(30 * (s + 1) - 5));
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: 'sample-tx-salary-$s',
              day: day,
              kind: 'income',
              amountMinor: 5000000,
              categoryId: Value(salaryCat),
              note: const Value('Salary'),
              source: const Value('sample'),
              createdAtUtc: '${day}T09:00:00.000Z',
            ),
          );
    }
  }
}

/// What was bought, its category, and the amount in minor units.
const List<(String, String, int)> _spending = [
  ('Vegetables', 'groceries', 45000),
  ('Lunch', 'out', 25000),
  ('Bus fare', 'travel', 5000),
  ('Milk and eggs', 'groceries', 35000),
  ('Tea and snacks', 'out', 12000),
  ('Movie ticket', 'fun', 40000),
  ('Rice and lentils', 'groceries', 95000),
  ('Taxi', 'travel', 30000),
  ('Phone top-up', 'bills', 20000),
  ('Fruit', 'groceries', 28000),
  ('Dinner out', 'out', 65000),
];

class _MealSpec {
  const _MealSpec(this.type, this.items);
  final String type;
  final List<_ItemSpec> items;
}

class _ItemSpec {
  const _ItemSpec(this.name, this.kcal, this.proteinG, this.carbsG, this.fatG);
  final String name;
  final int kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
}
