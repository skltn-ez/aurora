import 'dart:async';

import 'package:aurora/data/data.dart';

/// A clock the test can move forward.
class MutableClock {
  MutableClock(this.now, {this.zoneName = 'UTC', ZoneResolver? zones})
    : _zones = zones ?? const UtcZoneResolver();

  DateTime now;
  final String zoneName;
  final ZoneResolver _zones;

  AppClock get ctx =>
      AppClock(clock: () => now, zones: _zones, zoneName: zoneName);

  void advance(Duration d) => now = now.add(d);
}

/// A [ZoneResolver] scripted by UTC breakpoints: the offset in force is the
/// one from the latest step at or before the instant. Used for DST tests.
class StepZone extends ZoneResolver {
  StepZone(List<(DateTime, int)> steps)
    : _steps = (steps.toList()..sort((a, b) => a.$1.compareTo(b.$1)));

  final List<(DateTime, int)> _steps;

  @override
  int offsetMinutes(String zone, DateTime utc) {
    var offset = _steps.first.$2;
    for (final (start, minutes) in _steps) {
      if (!utc.isBefore(start)) offset = minutes;
    }
    return offset;
  }
}

/// Everything a test needs: in-memory database (defaults auto-seeded), a
/// movable clock, and every repository.
class Env {
  Env({DateTime? now, String zone = 'UTC', ZoneResolver? zones})
    : clock = MutableClock(
        now ?? DateTime.utc(2025, 12, 22, 9),
        zoneName: zone,
        zones: zones,
      ) {
    db = AuroraDatabase.memory();
  }

  late final AuroraDatabase db;
  final MutableClock clock;

  late final AppClock ctx = clock.ctx;
  late final SettingsRepository settings = SettingsRepository(db, ctx);
  late final TaskRepository tasks = TaskRepository(db, ctx);
  late final GroupRepository groups = GroupRepository(db, ctx);
  late final HabitRepository habits = HabitRepository(db, ctx);
  late final FoodRepository food = FoodRepository(db, ctx);
  late final MoneyRepository money = MoneyRepository(db, ctx, settings);
  late final WishRepository wishes = WishRepository(db, ctx, settings);
  late final CalendarRepository calendar = CalendarRepository(db, ctx);
  late final ChatRepository chat = ChatRepository(db, ctx);
  late final SuggestionRepository suggestions = SuggestionRepository(db, ctx);
  late final MemoryRepository memory = MemoryRepository(db, ctx);
  late final HistoryRepository history = HistoryRepository(db, ctx);
  late final ExportService export = ExportService(db, ctx);

  Future<void> close() => db.close();
}

/// Pull the next emission of [stream] after [act] runs.
Future<T> nextEmission<T>(Stream<T> stream, Future<void> Function() act) async {
  final it = StreamIterator(stream);
  if (!await it.moveNext()) throw StateError('stream closed early');
  final pending = it.moveNext();
  await act();
  if (!await pending) throw StateError('stream closed before next emission');
  return it.current;
}

/// Count rows in every table (for delete-everything checks).
Future<Map<String, int>> tableCounts(AuroraDatabase db) async => {
  'settings': (await db.select(db.settings).get()).length,
  'categories': (await db.select(db.categories).get()).length,
  'taskGroups': (await db.select(db.taskGroups).get()).length,
  'tasks': (await db.select(db.tasks).get()).length,
  'taskCompletions': (await db.select(db.taskCompletions).get()).length,
  'habits': (await db.select(db.habits).get()).length,
  'habitSteps': (await db.select(db.habitSteps).get()).length,
  'habitEntries': (await db.select(db.habitEntries).get()).length,
  'meals': (await db.select(db.meals).get()).length,
  'mealItems': (await db.select(db.mealItems).get()).length,
  'transactions': (await db.select(db.transactions).get()).length,
  'bills': (await db.select(db.bills).get()).length,
  'calendarEvents': (await db.select(db.calendarEvents).get()).length,
  'chatMessages': (await db.select(db.chatMessages).get()).length,
  'suggestions': (await db.select(db.suggestions).get()).length,
  'memoryFacts': (await db.select(db.memoryFacts).get()).length,
  'memoryProposals': (await db.select(db.memoryProposals).get()).length,
  'wishes': (await db.select(db.wishes).get()).length,
  'wishEntries': (await db.select(db.wishEntries).get()).length,
  'changeLogs': (await db.select(db.changeLogs).get()).length,
  'changeTargets': (await db.select(db.changeTargets).get()).length,
};
