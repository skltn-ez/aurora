/// Stream providers the Settings panes need on top of the shared ones:
/// counts for subtitles, categories for Money, memory for the Memory pane.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../../link/link_ports.dart';
import '../../platform/reminders/reminders.dart';
import '../../platform/updates/updates.dart';
import 'settings_services.dart';

/// Distinct tasks known to the app. There is no repository count for tasks,
/// so this dedupes occurrences over a wide window by task id.
final taskCountProvider = StreamProvider<int>((ref) {
  return ref
      .watch(taskRepositoryProvider)
      .watchComingUp(days: 3650)
      .map(
        (List<TaskOccurrence> list) =>
            list.map((TaskOccurrence o) => o.task.id).toSet().length,
      );
});

/// How many habits exist.
final habitCountProvider = StreamProvider<int>(
  (ref) => ref.watch(habitRepositoryProvider).watchAll().map((l) => l.length),
);

/// Changes in the last 7 days, for the Analytics pane subtitle.
final analyticsTotalProvider = StreamProvider<int>(
  (ref) => ref
      .watch(historyRepositoryProvider)
      .watchAnalytics()
      .map((AnalyticsSummary a) => a.total),
);

/// Every saved memory fact.
final memoryFactsProvider = StreamProvider<List<MemoryFact>>(
  (ref) => ref.watch(memoryRepositoryProvider).watchFacts(),
);

/// The noticed fact waiting for an answer, if any.
final pendingMemoryProposalProvider = StreamProvider<MemoryProposal?>(
  (ref) => ref.watch(memoryRepositoryProvider).watchPendingProposal(),
);

/// Provider id -> last four characters of each saved AI/voice key. The
/// full key never leaves the [KeyStore]. Invalidate after a save or remove.
final savedKeysProvider = FutureProvider<Map<String, String>>(
  (ref) => ref.watch(keyStoreProvider).savedKeys(),
);

/// The Calendar pane's whole state, re-read when settings change.
final calendarPaneProvider = StreamProvider<CalendarPaneState>(
  (ref) => ref.watch(calendarsPortProvider).watchPane(),
);

/// Connected calendar provider ids.
final calendarConnectedProvider = StreamProvider<List<String>>(
  (ref) => ref.watch(calendarsPortProvider).watchConnected(),
);

/// When the calendars last synced.
final calendarLastSyncProvider = StreamProvider<DateTime?>(
  (ref) => ref.watch(calendarsPortProvider).watchLastSync(),
);

/// The current update-flow state.
final updateStateProvider = StreamProvider<UpdateState>(
  (ref) => ref.watch(updatesPortProvider).watchState(),
);

/// The computer link's state, for the Settings row and pane. Empty where
/// [computerLinkProvider] is null, such as in a browser.
final computerLinkStateProvider = StreamProvider<ComputerLinkState>((
  ref,
) async* {
  final ComputerLink? link = ref.watch(computerLinkProvider);
  if (link == null) return;
  yield link.state;
  yield* link.watch();
});

/// Whether Aurora may post notifications. Null when the answer cannot be
/// read, so the list and the Reminders pane show nothing rather than a wrong
/// warning. Tests replace this provider to stand in for the phone.
final notificationAccessProvider = FutureProvider<NotificationAccess?>((
  ref,
) async {
  try {
    final NotificationAccess access = await ref
        .watch(remindersPortProvider)
        .notificationAccess();
    return access == NotificationAccess.unknown ? null : access;
  } catch (_) {
    return null;
  }
});
