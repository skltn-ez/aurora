/// The pieces of Settings that other packages provide: AI/voice keys,
/// updates, reminder permissions, calendar accounts and data export/delete.
///
/// Each port's provider defaults to an honest "not available yet" version:
/// nothing fakes success and no sample accounts or keys exist. Real
/// implementations are wired in by overriding these providers.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/restore.dart';
import '../../platform/reminders/reminders.dart';
import '../../platform/updates/updates.dart';

export 'own_services.dart';

/// One service the user can bring their own key for. The key itself never
/// reaches the UI; only its last four characters are ever shown.
class KeyProviderInfo {
  const KeyProviderInfo({
    required this.id,
    required this.name,
    required this.site,
    this.keyPrefix,
  });

  /// Stable id used in settings and secure storage ('claude', 'openai', ...).
  final String id;
  final String name;

  /// Where the user makes a key, e.g. 'platform.claude.com'.
  final String site;

  /// How this service's keys begin, where that is fixed ('sk-ant-').
  final String? keyPrefix;
}

/// The result of storing a key.
sealed class KeySaveResult {
  const KeySaveResult();
}

/// The key was stored; [last4] is the only part the UI may show.
final class KeySaved extends KeySaveResult {
  const KeySaved(this.last4);

  final String last4;
}

/// The key was refused. [message] is safe to show; it never contains the
/// key text.
final class KeyRejected extends KeySaveResult {
  const KeyRejected(this.message);

  final String message;
}

/// Secure storage for the user's own AI and voice keys, plus a way to test
/// them against the service.
abstract class KeyStore {
  /// The services a key can be saved for.
  List<KeyProviderInfo> get providers;

  /// Provider id -> last four characters of the saved key. The full key is
  /// never read back into the UI.
  Future<Map<String, String>> savedKeys();

  /// Store [key] for [providerId] after the service accepts it. Returns the
  /// last four characters on success.
  Future<KeySaveResult> save(String providerId, String key);

  /// Remove the saved key for [providerId].
  Future<void> remove(String providerId);

  /// Ask the service whether its saved key still works.
  Future<bool> test(String providerId);
}

/// The key providers the design lists, with where keys are made.
const List<KeyProviderInfo> keyProviderCatalog = <KeyProviderInfo>[
  KeyProviderInfo(
    id: 'claude',
    name: 'Claude',
    site: 'platform.claude.com',
    keyPrefix: 'sk-ant-',
  ),
  KeyProviderInfo(
    id: 'openai',
    name: 'OpenAI',
    site: 'platform.openai.com',
    keyPrefix: 'sk-',
  ),
  KeyProviderInfo(id: 'gemini', name: 'Gemini', site: 'aistudio.google.com'),
  KeyProviderInfo(id: 'eleven', name: 'ElevenLabs', site: 'elevenlabs.io'),
  KeyProviderInfo(
    id: 'deepgram',
    name: 'Deepgram',
    site: 'console.deepgram.com',
  ),
];

/// Default [KeyStore]: lists the real providers but has nowhere to keep or
/// check keys yet, so every save is refused honestly.
class UnavailableKeyStore implements KeyStore {
  const UnavailableKeyStore();

  @override
  List<KeyProviderInfo> get providers => keyProviderCatalog;

  @override
  Future<Map<String, String>> savedKeys() async => const <String, String>{};

  @override
  Future<KeySaveResult> save(String providerId, String key) async =>
      const KeyRejected("Saving keys isn't available in this build yet.");

  @override
  Future<void> remove(String providerId) async {}

  @override
  Future<bool> test(String providerId) async => false;
}

/// The update flow from `lib/platform/updates`, as the Updates pane needs
/// it. Screens watch [watchState]; the real adapter wraps
/// `UpdateController`.
abstract class UpdatesPort {
  /// False until the update package is wired in; the pane then says so
  /// instead of pretending to check.
  bool get isAvailable;

  /// The current update state.
  Stream<UpdateState> watchState();

  /// The installed version name, for "Version X" text.
  String get currentVersion;

  /// When the last check finished, for "Last checked …".
  DateTime? get lastCheckedAt;

  /// Ask GitHub for the latest release.
  Future<void> checkForUpdates();

  /// Start downloading the found release.
  Future<void> download();

  /// Stop a running check or download.
  void cancel();

  /// Hand the verified APK to Android's installer.
  Future<void> install();

  /// Open Android's "allow from this source" screen.
  Future<void> openInstallSettings();

  /// The pane's retry button: failed checks check again, failed or unsafe
  /// downloads download again.
  Future<void> retry();

  /// Leave a finished or refused flow and show the idle card again.
  void dismiss();
}

/// Default [UpdatesPort]: unavailable, so the pane shows an honest note.
class UnavailableUpdatesPort implements UpdatesPort {
  const UnavailableUpdatesPort();

  @override
  bool get isAvailable => false;

  @override
  Stream<UpdateState> watchState() =>
      Stream<UpdateState>.value(UpdateIdle(currentVersion: currentVersion));

  @override
  String get currentVersion => '—';

  @override
  DateTime? get lastCheckedAt => null;

  @override
  Future<void> checkForUpdates() async {}

  @override
  Future<void> download() async {}

  @override
  void cancel() {}

  @override
  Future<void> install() async {}

  @override
  Future<void> openInstallSettings() async {}

  @override
  Future<void> retry() async {}

  @override
  void dismiss() {}
}

/// Notification and exact-alarm permissions plus the reminders "Test it"
/// button, as the Reminders pane needs them.
abstract class RemindersPort {
  /// Current notification permission.
  Future<NotificationAccess> notificationAccess();

  /// Ask for notification permission.
  Future<NotificationAccess> requestNotifications();

  /// Whether exact alarms are allowed; null when the platform cannot say.
  Future<bool?> exactAlarmsAllowed();

  /// Ask for exact alarms where the OS supports asking.
  Future<bool?> requestExactAlarms();

  /// Set a test reminder that rings in one minute, through a real alarm.
  /// False when unavailable.
  Future<bool> testReminder();

  /// Open the system notification settings for this app.
  Future<bool> openSettings();
}

/// Default [RemindersPort]: every answer is "unknown", which the pane shows
/// as not set up yet.
class UnavailableRemindersPort implements RemindersPort {
  const UnavailableRemindersPort();

  @override
  Future<NotificationAccess> notificationAccess() async =>
      NotificationAccess.unknown;

  @override
  Future<NotificationAccess> requestNotifications() async =>
      NotificationAccess.unknown;

  @override
  Future<bool?> exactAlarmsAllowed() async => null;

  @override
  Future<bool?> requestExactAlarms() async => null;

  @override
  Future<bool> testReminder() async => false;

  @override
  Future<bool> openSettings() async => false;
}

/// A calendar the user can connect (Google, Outlook, the phone's own).
class CalendarProviderInfo {
  const CalendarProviderInfo({
    required this.id,
    required this.name,
    required this.site,
    required this.detail,
    required this.continueLabel,
  });

  /// 'google', 'outlook' or 'phone'.
  final String id;

  /// Row title, e.g. 'Google Calendar'.
  final String name;

  /// Who the sign-in is with, e.g. 'Google'.
  final String site;

  /// The sheet's explanation line.
  final String detail;

  /// The sheet's main button, e.g. 'Continue to Google' or 'Allow access'.
  final String continueLabel;
}

/// The calendar providers the design offers.
const List<CalendarProviderInfo> calendarProviderCatalog =
    <CalendarProviderInfo>[
      CalendarProviderInfo(
        id: 'google',
        name: 'Google Calendar',
        site: 'Google',
        detail: 'You sign in with Google and come straight back.',
        continueLabel: 'Continue to Google',
      ),
      CalendarProviderInfo(
        id: 'outlook',
        name: 'Outlook',
        site: 'Microsoft',
        detail: 'You sign in with Microsoft and come straight back.',
        continueLabel: 'Continue to Microsoft',
      ),
      CalendarProviderInfo(
        id: 'phone',
        name: 'Phone calendar',
        site: 'Phone',
        detail: 'Your phone asks you to allow it.',
        continueLabel: 'Allow access',
      ),
    ];

/// Whether Aurora may read the phone's calendars.
enum CalendarAccess { granted, denied }

/// The answer to the calendar prompt.
enum CalendarAccessResult { granted, refused }

/// One calendar on the phone, of an account the user can connect.
class CalendarChoice {
  const CalendarChoice({
    required this.id,
    required this.providerId,
    required this.name,
    required this.account,
    required this.writable,
    required this.primary,
    required this.visible,
    this.color,
  });

  /// The calendar's own colour as an ARGB int, when it has one.
  final int? color;

  /// The provider's calendar id, the key the sync settings use.
  final String id;

  /// 'google', 'outlook' or 'phone'.
  final String providerId;

  /// The calendar's own name, e.g. 'Work'.
  final String name;

  /// The account it belongs to, e.g. 'me@example.com'.
  final String account;

  /// Whether Aurora may create events in it.
  final bool writable;

  /// The account's main calendar.
  final bool primary;

  /// Whether the phone shows it. Hidden ones are listed with their switch
  /// off.
  final bool visible;
}

/// The Calendar pane's state, read fresh from settings and the phone.
class CalendarPaneState {
  const CalendarPaneState({
    required this.access,
    required this.connected,
    required this.calendars,
    required this.selected,
    required this.home,
    required this.way,
    required this.lastGoodSync,
    required this.syncFailed,
  });

  /// Nothing connected, nothing chosen, and no access.
  static const CalendarPaneState empty = CalendarPaneState(
    access: CalendarAccess.denied,
    connected: <String>[],
    calendars: <CalendarChoice>[],
    selected: <String>{},
    home: null,
    way: 'both',
    lastGoodSync: null,
    syncFailed: false,
  );

  final CalendarAccess access;

  /// Connected provider ids. Only providers that are stored as connected,
  /// with access granted and an account still on the phone.
  final List<String> connected;

  /// The calendars of the connected providers, in display order.
  final List<CalendarChoice> calendars;

  /// The chosen calendar ids.
  final Set<String> selected;

  /// The calendar new events go to, or null when there is none (read only,
  /// or no writable chosen calendar).
  final String? home;

  /// `calendarSyncWay`: 'both' or 'read'.
  final String way;

  /// When the last sync that finished without error ran.
  final DateTime? lastGoodSync;

  /// True when the latest sync failed.
  final bool syncFailed;
}

/// Calendar accounts and sync, as the Calendar pane and connect sheet need
/// them. Connection, the chosen calendars and the home calendar all go to the
/// same settings keys the sync reads.
abstract class CalendarsPort {
  /// False until calendar sync is wired in.
  bool get isAvailable;

  /// The connectable providers, in display order.
  List<CalendarProviderInfo> get providers;

  /// The pane's state, re-read when settings change.
  Stream<CalendarPaneState> watchPane();

  /// Ids of the connected providers.
  Stream<List<String>> watchConnected();

  /// When the last sync finished without error, for "Last synced …".
  Stream<DateTime?> watchLastSync();

  /// Asks the phone for calendar access.
  Future<CalendarAccessResult> requestAccess();

  /// Opens the app's permission page, where a refused access can be turned on.
  Future<void> openSettings();

  /// The calendars on the phone that belong to [providerId]'s accounts.
  /// Empty when the phone has no such account.
  Future<List<CalendarChoice>> accountsOf(String providerId);

  /// Connects [providerId] with the calendars in [selected] (only the ones of
  /// its accounts count). Returns false, connecting nothing, when there is no
  /// such account or access is missing. [home] is the calendar for new events
  /// when [way] is 'both'.
  Future<bool> connect(
    String providerId, {
    required String way,
    required Set<String> selected,
    String? home,
  });

  /// Disconnects [providerId] and forgets all its calendars in Aurora. Events
  /// stay on the phone and the user's tasks stay.
  Future<bool> disconnect(String providerId);

  /// Chooses or unchooses one calendar. Unchoosing forgets its events in
  /// Aurora (never on the phone).
  Future<void> setCalendarOn(String calendarId, bool on);

  /// Makes [calendarId] the calendar new events go to.
  Future<void> setHome(String calendarId);

  /// Sets `calendarSyncWay`. 'both' makes sure a home calendar is chosen.
  Future<void> setWay(String way);

  /// Sync connected calendars now. A failed sync is recorded for the pane.
  Future<bool> syncNow();
}

/// Default [CalendarsPort]: the real provider list, no accounts, and every
/// action reports it cannot run yet.
class UnavailableCalendarsPort implements CalendarsPort {
  const UnavailableCalendarsPort();

  @override
  bool get isAvailable => false;

  @override
  List<CalendarProviderInfo> get providers => calendarProviderCatalog;

  @override
  Stream<CalendarPaneState> watchPane() =>
      Stream<CalendarPaneState>.value(CalendarPaneState.empty);

  @override
  Stream<List<String>> watchConnected() =>
      Stream<List<String>>.value(const <String>[]);

  @override
  Stream<DateTime?> watchLastSync() => Stream<DateTime?>.value(null);

  @override
  Future<CalendarAccessResult> requestAccess() async =>
      CalendarAccessResult.refused;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<CalendarChoice>> accountsOf(String providerId) async =>
      const <CalendarChoice>[];

  @override
  Future<bool> connect(
    String providerId, {
    required String way,
    required Set<String> selected,
    String? home,
  }) async => false;

  @override
  Future<bool> disconnect(String providerId) async => false;

  @override
  Future<void> setCalendarOn(String calendarId, bool on) async {}

  @override
  Future<void> setHome(String calendarId) async {}

  @override
  Future<void> setWay(String way) async {}

  @override
  Future<bool> syncNow() async => false;
}

/// What happened when the export file was shared.
enum ExportOutcome {
  /// The share sheet finished and the file went somewhere.
  saved,

  /// The person closed the share sheet without choosing anything.
  closed,

  /// Writing the file or the share failed.
  failed,
}

/// Export, put a copy back and delete-everything, as the Your data pane
/// needs them.
abstract class DataPort {
  /// False until export/delete is wired in.
  bool get isAvailable;

  /// Write the export file and share it. Says whether it was saved, the
  /// share sheet was closed, or it failed.
  Future<ExportOutcome> exportFile();

  /// The text of the copy the person chose, or null when the picker closed.
  /// Throws [RestoreException] when the file cannot be read as a copy.
  Future<String?> pickCopy();

  /// Check [json] and count its rows without writing anything.
  RestorePreview previewCopy(String json);

  /// Replace everything in Aurora with [json].
  Future<void> putBack(String json);

  /// Delete everything. There is no undo: the change log goes with it.
  Future<bool> deleteEverything();
}

/// Default [DataPort]: honestly unavailable.
class UnavailableDataPort implements DataPort {
  const UnavailableDataPort();

  @override
  bool get isAvailable => false;

  @override
  Future<ExportOutcome> exportFile() async => ExportOutcome.failed;

  @override
  Future<String?> pickCopy() async => null;

  @override
  RestorePreview previewCopy(String json) =>
      throw const RestoreException(RestoreProblem.damaged);

  @override
  Future<void> putBack(String json) async {
    throw const RestoreException(RestoreProblem.damaged);
  }

  @override
  Future<bool> deleteEverything() async => false;
}

/// The ports Settings reads. Real packages override these providers.
final keyStoreProvider = Provider<KeyStore>(
  (ref) => const UnavailableKeyStore(),
);

final updatesPortProvider = Provider<UpdatesPort>(
  (ref) => const UnavailableUpdatesPort(),
);

final remindersPortProvider = Provider<RemindersPort>(
  (ref) => const UnavailableRemindersPort(),
);

final calendarsPortProvider = Provider<CalendarsPort>(
  (ref) => const UnavailableCalendarsPort(),
);

final dataPortProvider = Provider<DataPort>(
  (ref) => const UnavailableDataPort(),
);
