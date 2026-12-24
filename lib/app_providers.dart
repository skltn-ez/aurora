/// Shared access to the database and its repositories.
///
/// Screens read these and never build a repository themselves. `main` and
/// tests override [databaseProvider] and [appClockProvider].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/data.dart';

final databaseProvider = Provider<AuroraDatabase>(
  (ref) => throw UnimplementedError('override databaseProvider'),
);

final appClockProvider = Provider<AppClock>(
  (ref) => throw UnimplementedError('override appClockProvider'),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(
    ref.watch(databaseProvider),
    ref.watch(appClockProvider),
  ),
);

final taskRepositoryProvider = Provider<TaskRepository>(
  (ref) =>
      TaskRepository(ref.watch(databaseProvider), ref.watch(appClockProvider)),
);

final habitRepositoryProvider = Provider<HabitRepository>(
  (ref) =>
      HabitRepository(ref.watch(databaseProvider), ref.watch(appClockProvider)),
);

final foodRepositoryProvider = Provider<FoodRepository>(
  (ref) =>
      FoodRepository(ref.watch(databaseProvider), ref.watch(appClockProvider)),
);

final moneyRepositoryProvider = Provider<MoneyRepository>(
  (ref) => MoneyRepository(
    ref.watch(databaseProvider),
    ref.watch(appClockProvider),
    ref.watch(settingsRepositoryProvider),
  ),
);

final wishRepositoryProvider = Provider<WishRepository>(
  (ref) => WishRepository(
    ref.watch(databaseProvider),
    ref.watch(appClockProvider),
    ref.watch(settingsRepositoryProvider),
  ),
);

final calendarRepositoryProvider = Provider<CalendarRepository>(
  (ref) => CalendarRepository(
    ref.watch(databaseProvider),
    ref.watch(appClockProvider),
  ),
);

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) =>
      ChatRepository(ref.watch(databaseProvider), ref.watch(appClockProvider)),
);

final suggestionRepositoryProvider = Provider<SuggestionRepository>(
  (ref) => SuggestionRepository(
    ref.watch(databaseProvider),
    ref.watch(appClockProvider),
  ),
);

final historyRepositoryProvider = Provider<HistoryRepository>(
  (ref) => HistoryRepository(
    ref.watch(databaseProvider),
    ref.watch(appClockProvider),
  ),
);

/// All settings, live.
final settingsProvider = StreamProvider<Map<String, Setting>>(
  (ref) => ref.watch(settingsRepositoryProvider).watchAll(),
);

final memoryRepositoryProvider = Provider<MemoryRepository>(
  (ref) => MemoryRepository(
    ref.watch(databaseProvider),
    ref.watch(appClockProvider),
  ),
);

/// Whether Aurora may write to the phone's calendars, which the Calendar
/// settings and the event sheet read. Defaults to false; the shell overrides
/// it with `calendarWritesEnabled` from lib/shell/services.dart, so the one
/// switch lives there.
final calendarWritesEnabledProvider = Provider<bool>((ref) => false);

/// What the Calendar settings and the event sheet say while writing is off.
const String calendarReadOnlyNote =
    "For now I only read your calendars. I don't change them.";
