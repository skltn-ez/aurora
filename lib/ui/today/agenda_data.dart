/// Shared agenda math and stream providers for Today and Agenda.
library;

import 'dart:async';
import 'dart:convert';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Task groups, live.
final groupsProvider = StreamProvider.autoDispose<List<TaskGroup>>(
  (ref) => ref.watch(groupRepositoryProvider).watchGroups(),
);

final groupRepositoryProvider = Provider<GroupRepository>(
  (ref) =>
      GroupRepository(ref.watch(databaseProvider), ref.watch(appClockProvider)),
);

/// The current `yyyy-MM-dd` day. Emits right away, again at each local
/// midnight, and whenever the app returns to the foreground, so providers
/// and pages that read `today()` once do not go stale while the app stays
/// open.
final todayKeyProvider = StreamProvider.autoDispose<String>((ref) {
  final AppClock clock = ref.watch(appClockProvider);
  late StreamController<String> controller;
  Timer? timer;
  AppLifecycleListener? lifecycle;
  var cancelled = false;

  void emit() {
    if (!cancelled && !controller.isClosed) controller.add(clock.today());
  }

  void scheduleMidnight() {
    final DateTime now = clock.now();
    final DateTime next = DateTime(now.year, now.month, now.day + 1);
    timer?.cancel();
    timer = Timer(next.difference(now), () {
      emit();
      scheduleMidnight();
    });
  }

  controller = StreamController<String>(
    onListen: () {
      emit();
      scheduleMidnight();
      lifecycle = AppLifecycleListener(onResume: emit);
    },
    onCancel: () {
      cancelled = true;
      timer?.cancel();
      lifecycle?.dispose();
      lifecycle = null;
      return controller.close();
    },
  );
  return controller.stream;
});

/// The current time, re-emitted at each minute boundary. Watch it wherever
/// "What's next" depends on the time, so events drop off when they end.
final nowTickProvider = StreamProvider.autoDispose<DateTime>((ref) {
  final AppClock clock = ref.watch(appClockProvider);
  late StreamController<DateTime> controller;
  Timer? timer;
  var cancelled = false;

  void emit() {
    if (!cancelled && !controller.isClosed) controller.add(clock.now());
  }

  void scheduleNextMinute() {
    final DateTime now = clock.now();
    timer?.cancel();
    // Counted from the seconds, so a UTC clock works like a local one.
    timer = Timer(
      Duration(seconds: 60 - now.second) -
          Duration(milliseconds: now.millisecond),
      () {
        emit();
        scheduleNextMinute();
      },
    );
  }

  controller = StreamController<DateTime>(
    onListen: () {
      emit();
      scheduleNextMinute();
    },
    onCancel: () {
      cancelled = true;
      timer?.cancel();
      return controller.close();
    },
  );
  return controller.stream;
});

/// Task occurrences for the next two weeks, including today.
final taskOccurrencesProvider =
    StreamProvider.autoDispose<List<TaskOccurrence>>((ref) {
      ref.watch(todayKeyProvider);
      return ref.watch(taskRepositoryProvider).watchComingUp(days: 14);
    });

/// Unfinished one-off tasks due today or earlier
/// ([TaskRepository.watchOpen]). Overdue rows lead the Today list.
final openTasksProvider = StreamProvider.autoDispose<List<TaskOccurrence>>((
  ref,
) {
  ref.watch(todayKeyProvider);
  return ref.watch(taskRepositoryProvider).watchOpen();
});

/// Calendar events for the next two weeks as agenda rows.
final calendarItemsProvider = StreamProvider.autoDispose<List<AgendaItem>>((
  ref,
) {
  ref.watch(todayKeyProvider);
  return ref.watch(calendarRepositoryProvider).watchComingUp(days: 14);
});

/// Open suggestions, oldest first.
final openSuggestionsProvider = StreamProvider.autoDispose<List<Suggestion>>(
  (ref) => ref.watch(suggestionRepositoryProvider).watchOpen(),
);

/// Unsettled bills, for the pay-instead-of-done task rule.
final openBillsProvider = StreamProvider.autoDispose<List<Bill>>(
  (ref) => ref.watch(moneyRepositoryProvider).watchBills(unsettledOnly: true),
);

/// Every bill, paid ones included, so a paid bill still reads as a bill.
final allBillsProvider = StreamProvider.autoDispose<List<Bill>>(
  (ref) => ref.watch(moneyRepositoryProvider).watchBills(),
);

/// Today's nutrition totals.
final todayFoodTotalsProvider = StreamProvider.autoDispose<FoodTotals>((ref) {
  ref.watch(todayKeyProvider);
  return ref
      .watch(foodRepositoryProvider)
      .watchDayTotals(ref.watch(appClockProvider).today());
});

/// The current month's money budget.
final monthBudgetProvider = StreamProvider.autoDispose<MonthBudget>((ref) {
  ref.watch(todayKeyProvider);
  return ref.watch(moneyRepositoryProvider).watchMonthBudget();
});

/// The currency setting, `Rs` until settings have loaded.
final currencyProvider = Provider<String>((ref) {
  final Map<String, Setting>? all = ref.watch(settingsProvider).value;
  final String? value = all?[SettingKeys.currency]?.value;
  return value == null || value.isEmpty ? 'Rs' : value;
});

/// Distinct calendar source names over every stored event. Used for the
/// "calendar connected" checks until a real accounts table exists.
final eventSourcesProvider = StreamProvider.autoDispose<Set<String>>((ref) {
  ref.watch(todayKeyProvider);
  final AppClock clock = ref.watch(appClockProvider);
  final String today = clock.today();
  return ref
      .watch(calendarRepositoryProvider)
      .watchRange(addDays(today, -3650), addDays(today, 3650))
      .map(
        (List<CalendarEvent> events) =>
            events.map((CalendarEvent e) => e.source).toSet(),
      );
});

/// The task occurrence a sheet edits, looked up across a wide window so
/// overdue one-offs still open. Null while loading or when the task is gone.
final taskSheetProvider = FutureProvider.autoDispose
    .family<TaskOccurrence?, ({String taskId, String day})>(
      (ref, key) => ref
          .watch(taskRepositoryProvider)
          .occurrencesBetween(key.day, addDays(key.day, 400))
          .then((List<TaskOccurrence> list) {
            for (final TaskOccurrence o in list) {
              if (o.task.id == key.taskId) return o;
            }
            return null;
          }),
    );

/// The calendar event an event sheet edits.
final eventSheetProvider = FutureProvider.autoDispose
    .family<CalendarEvent?, String>(
      (ref, id) => ref.watch(calendarRepositoryProvider).byId(id),
    );

/// The longest reminder lead among the stored copies of the event with row
/// [id]. Null when the row does not exist.
final eventGroupLeadProvider = FutureProvider.autoDispose.family<int?, String>((
  ref,
  id,
) async {
  final List<CalendarEvent> rows = await ref
      .watch(calendarRepositoryProvider)
      .sameEventRows(id);
  if (rows.isEmpty) return null;
  return rows
      .map((CalendarEvent e) => e.reminderLeadMinutes)
      .reduce((int a, int b) => a > b ? a : b);
});

/// What the event sheet's Place part starts from. [own] is the place the user
/// typed, [calendar] the calendar's, [forAll] whether [own] is for every event
/// with this title, and [sameTitle] how many such events there are.
typedef EventPlace = ({
  String? own,
  String? calendar,
  bool forAll,
  int sameTitle,
});

final eventPlaceProvider = FutureProvider.autoDispose
    .family<EventPlace?, String>((ref, id) async {
      final CalendarRepository repo = ref.watch(calendarRepositoryProvider);
      final List<CalendarEvent> rows = await repo.sameEventRows(id);
      if (rows.isEmpty) return null;
      return (
        own: rows.map((CalendarEvent e) => e.ownLocation).nonNulls.firstOrNull,
        calendar: rows
            .map((CalendarEvent e) => e.location)
            .nonNulls
            .firstOrNull,
        forAll: rows.any((CalendarEvent e) => e.ownLocationAll ?? false),
        sameTitle: await repo.sameTitleCount(id),
      );
    });

/// `2 h 30 min` style length, empty when the event has no end.
String lengthText(int? startMinutes, int? endMinutes) {
  if (startMinutes == null || endMinutes == null) return '';
  final int minutes = endMinutes - startMinutes;
  if (minutes <= 0) return '';
  return <String>[
    if (minutes >= 60) '${minutes ~/ 60} h',
    if (minutes % 60 != 0) '${minutes % 60} min',
  ].join(' ');
}

/// Decode a suggestion payload JSON object, tolerating bad input.
Map<String, Object?>? decodePayload(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  try {
    final Object? decoded = jsonDecode(payload);
    if (decoded is Map) {
      return decoded.map((Object? k, Object? v) => MapEntry('$k', v));
    }
  } catch (_) {}
  return null;
}

const List<String> _months = <String>[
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

const List<String> _weekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _weekdayName(String key) => _weekdays[weekdayOf(key)];

String _monthDay(String key) {
  final p = parseDay(key);
  return '${p.day} ${_months[p.month - 1]}';
}

/// `Today`, `Tomorrow`, a weekday inside the next week, or a short date.
String dayLabel(String day, {required String today}) {
  final diff = daysBetween(today, day);
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff >= 2 && diff <= 6) return _weekdayName(day);
  return _monthDay(day);
}

/// Agenda section heading: relative labels for the near week, then a date.
String dayHeading(String day, {required String today}) {
  final diff = daysBetween(today, day);
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff >= 2 && diff <= 6) return _weekdayName(day);
  return '${_weekdayName(day)} ${_monthDay(day)}';
}

/// Header-style day, matching `Tuesday 23 December`.
String longDayLabel(String day) => '${_weekdayName(day)} ${_monthDay(day)}';

/// The day choices in the task sheet: the next seven days, plus the current
/// day when the task sits outside that window.
List<String> dayChoices(String selected, {required String today}) {
  final out = <String>[];
  if (daysBetween(today, selected).abs() > 6) out.add(selected);
  for (var i = 0; i < 7; i++) {
    final day = addDays(today, i);
    if (!out.contains(day)) out.add(day);
  }
  return out;
}

/// Short label for a day-choice chip.
String dayChoiceLabel(String day, {required String today}) {
  final diff = daysBetween(today, day);
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff >= 2 && diff <= 6) return _weekdayName(day);
  return _monthDay(day);
}

/// The zone used when a row does not carry its own.
String defaultZone(Map<String, Setting> settings, AppClock clock) {
  final value = SettingsRepository.stringOf(settings, SettingKeys.timeZone);
  return value == null || value.isEmpty ? clock.zoneName : value;
}

/// Splits task occurrences into the Today rows and the Coming up rows.
///
/// [window] is the coming-up window (today through about two weeks);
/// [open] is [TaskRepository.watchOpen] (unfinished one-off tasks due today
/// or earlier). Overdue one-offs lead the Today list, oldest first, and
/// count toward [left]. Coming up keeps each repeating task once, on its
/// next day, and only when the task has no occurrence today.
({List<TaskOccurrence> today, List<TaskOccurrence> later, int left})
todayAndComingUp(
  List<TaskOccurrence> window,
  List<TaskOccurrence> open, {
  required String today,
}) {
  final List<TaskOccurrence> overdue = <TaskOccurrence>[
    for (final TaskOccurrence o in open)
      if (o.day.compareTo(today) < 0 && !o.done) o,
  ];
  final List<TaskOccurrence> todayItems = <TaskOccurrence>[
    ...overdue,
    for (final TaskOccurrence o in window)
      if (o.day == today) o,
  ];
  final Set<String> onToday = <String>{
    for (final TaskOccurrence o in window)
      if (o.day == today) o.task.id,
  };
  final Set<String> seen = <String>{};
  final List<TaskOccurrence> later = <TaskOccurrence>[
    for (final TaskOccurrence o in window)
      if (o.day != today &&
          (o.repeats ? !onToday.contains(o.task.id) : true) &&
          seen.add(o.task.id))
        o,
  ];
  return (
    today: todayItems,
    later: later,
    left: todayItems.where((TaskOccurrence o) => !o.done).length,
  );
}

/// Merge timed task occurrences and calendar events by day, then start time.
List<AgendaItem> mergeAgendaItems(
  List<TaskOccurrence> tasks,
  List<AgendaItem> events,
) {
  final out = <AgendaItem>[];
  for (final o in tasks) {
    if (o.timeMinutes == null) continue;
    out.add(
      AgendaItem(
        key: 'task:${o.task.id}:${o.day}',
        title: o.task.title,
        day: o.day,
        isEvent: false,
        startMinutes: o.timeMinutes,
        timeZone: o.timeZone,
        taskId: o.task.id,
        done: o.done,
        reminderLeadMinutes: o.task.reminderLeadMinutes,
      ),
    );
  }
  for (final e in events) {
    if (e.allDay || e.startMinutes == null) continue;
    out.add(e);
  }
  out.sort((a, b) {
    final day = a.day.compareTo(b.day);
    if (day != 0) return day;
    final at = (a.startMinutes ?? 99999).compareTo(b.startMinutes ?? 99999);
    if (at != 0) return at;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });
  return out;
}

/// True when a timed item on today has already started.
bool agendaItemIsPast(
  AgendaItem item, {
  required AppClock clock,
  required String zone,
}) {
  final start = item.startMinutes;
  if (start == null || item.day != clock.today()) return false;
  final at = resolveLocal(item.timeZone ?? zone, item.day, start, clock.zones);
  return at.isBefore(clock.now().toUtc());
}

/// What "What's next" still shows: no done task, and no event that has ended.
/// An event that has started but not ended stays, and so does an unfinished
/// task whose time has passed. Keeps the input order.
List<AgendaItem> upcomingItems(
  List<AgendaItem> items, {
  required AppClock clock,
  required String zone,
}) => <AgendaItem>[
  for (final AgendaItem item in items)
    if (!item.done &&
        !(item.isEvent &&
            eventIsOver(
              eventSpanOfItem(item),
              now: clock.now(),
              zones: clock.zones,
              defaultZone: zone,
            )))
      item,
];

/// The next timed item of [upcomingItems] and the one after it, when that one
/// is on the same day.
({AgendaItem? next, AgendaItem? then}) agendaPlan(
  List<AgendaItem> items, {
  required AppClock clock,
  required String zone,
}) {
  final upcoming = upcomingItems(
    items,
    clock: clock,
    zone: zone,
  ).where((item) => item.startMinutes != null).toList();
  if (upcoming.isEmpty) return (next: null, then: null);
  final next = upcoming.first;
  final then = upcoming.length > 1 && upcoming[1].day == next.day
      ? upcoming[1]
      : null;
  return (next: next, then: then);
}

/// `10:00 to 10:45 am` style event length.
String eventSpan(AgendaItem item) {
  final start = item.startMinutes;
  if (start == null) return '';
  final end = item.endMinutes;
  if (end == null || end <= start) return clockText(start);
  final a = clockText(start);
  final b = clockText(end);
  final sameMeridiem = a.endsWith('am') == b.endsWith('am');
  if (!sameMeridiem) return '$a to $b';
  final shortStart = a.substring(0, a.length - 3).trimRight();
  return '$shortStart to $b';
}

/// Human calendar/source name without shipping sample account names.
String sourceLabel(String? source) {
  if (source == null || source.isEmpty) return 'Calendar';
  // A phone calendar id is a number. It is never a name, so it is not shown.
  if (RegExp(r'^\d+$').hasMatch(source)) return 'Calendar';
  final s = source.toLowerCase();
  if (s.contains('google')) return 'Google Calendar';
  if (s.contains('outlook') || s.contains('microsoft')) return 'Outlook';
  if (s.contains('phone') || s.contains('device')) return 'Phone calendar';
  return source[0].toUpperCase() + source.substring(1);
}

/// Does this suggestion's category toggle allow it on Today?
bool suggestionEnabled(Suggestion suggestion, Map<String, Setting> settings) {
  bool flag(String key) =>
      SettingsRepository.boolOf(settings, key, fallback: true);
  return switch (suggestion.kind) {
    'food' => flag(SettingKeys.suggestionsFood),
    'money' => flag(SettingKeys.suggestionsMoney),
    'task' || 'calendar' => flag(SettingKeys.suggestionsSchedule),
    'habit' || 'settings' => flag(SettingKeys.suggestionsInsights),
    _ => flag(SettingKeys.suggestionsInsights),
  };
}
