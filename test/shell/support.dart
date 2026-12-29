/// Fakes and a builder for the shell tests: an in-memory database, a fixed
/// clock, and every port replaced by a fake that records what it was asked.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/agent/checkins/checkin_scheduler.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/platform/calendar/calendar.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/platform/steps/steps.dart';
import 'package:aurora/platform/timers/timers.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:aurora/shell/ports/calendars_port.dart';
import 'package:aurora/shell/ports/data_port.dart';
import 'package:aurora/shell/ports/reminders_port.dart';
import 'package:aurora/shell/ports/updates_port.dart';
import 'package:aurora/shell/services.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:workmanager/workmanager.dart';

import '../data/helpers.dart';
import '../platform/calendar/helpers.dart';
import '../platform/steps/helpers.dart';

export '../data/helpers.dart' show Env;

/// Alarms and notifications kept in memory.
class FakeGateway implements AlarmGateway {
  final List<String> shown = <String>[];
  final List<AlarmRequest> scheduled = <AlarmRequest>[];

  /// When true, every notification call throws, as a broken plugin would.
  bool failShow = false;

  @override
  Future<List<PendingAlarm>> pendingAlarms() async => <PendingAlarm>[];

  @override
  Future<void> scheduleAlarm(AlarmRequest request) async {
    scheduled.add(request);
  }

  @override
  Future<void> cancelAlarm(int id) async {}

  @override
  Future<bool> canScheduleExact() async => true;

  @override
  Future<void> showNow({
    required int id,
    required String title,
    required String body,
    required String payload,
    required String snoozeLabel,
  }) async {
    if (failShow) throw StateError('notifications are unavailable');
    shown.add(title);
  }
}

/// Timer notifications kept in memory.
class FakeTimerGateway implements TimerGateway {
  final List<PhoneNotification> pending = <PhoneNotification>[];
  final List<PhoneNotification> active = <PhoneNotification>[];
  final List<TimerNotificationRequest> shown = <TimerNotificationRequest>[];
  final List<TimerAlarmRequest> scheduled = <TimerAlarmRequest>[];
  final List<int> cancelled = <int>[];
  final List<String> failures = <String>[];
  bool exact = true;
  bool failAll = false;

  @override
  Future<List<PhoneNotification>> pendingNotifications() async =>
      List.of(pending);

  @override
  Future<List<PhoneNotification>> activeNotifications() async =>
      List.of(active);

  @override
  Future<void> showNotification(TimerNotificationRequest request) async {
    if (failAll) throw StateError('notifications are unavailable');
    shown.add(request);
    active.removeWhere((n) => n.id == request.id);
    active.add(
      PhoneNotification(
        id: request.id,
        title: request.title,
        body: request.body,
        payload: request.payload,
      ),
    );
  }

  @override
  Future<void> scheduleAlarm(TimerAlarmRequest request) async {
    if (failAll) throw StateError('notifications are unavailable');
    scheduled.add(request);
    pending.removeWhere((n) => n.id == request.id);
    pending.add(
      PhoneNotification(
        id: request.id,
        title: request.title,
        body: request.body,
        payload: request.payload,
      ),
    );
  }

  @override
  Future<void> cancelNotification(int id) async {
    cancelled.add(id);
    pending.removeWhere((n) => n.id == id);
    active.removeWhere((n) => n.id == id);
  }

  bool notify = true;

  @override
  Future<bool> canNotify() async => notify;

  @override
  Future<bool> canScheduleExact() async => exact;

  @override
  Future<void> showFailure({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    if (failAll) throw StateError('notifications are unavailable');
    failures.add(title);
  }
}

/// Permissions that answer without touching the platform, and count asks.
class FakePermissions extends ReminderPermissions {
  FakePermissions();

  int notificationAsks = 0;

  @override
  Future<NotificationAccess> notificationAccess() async =>
      NotificationAccess.unknown;

  @override
  Future<NotificationAccess> requestNotifications() async {
    notificationAsks++;
    return NotificationAccess.unknown;
  }

  @override
  Future<bool?> exactAlarmsAllowed() async => null;

  @override
  Future<bool?> requestExactAlarms() async => null;

  @override
  Future<bool> openSettings() async => false;
}

/// The WorkManager host, with nothing registered.
class FakeJobHost implements CheckInJobHost {
  int registrations = 0;

  @override
  Future<void> initialize(Function callbackDispatcher) async {}

  @override
  Future<void> registerPeriodic({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
    required ExistingPeriodicWorkPolicy existingWorkPolicy,
    required Constraints constraints,
  }) async {
    registrations++;
  }
}

/// An assistant that answers nothing: the shell tests do not talk to it.
class QuietAssistant implements Assistant {
  @override
  Stream<List<ChatEntry>> watchChat() => Stream.value(const <ChatEntry>[]);

  @override
  Stream<bool> watchThinking() => Stream.value(false);

  @override
  Stream<List<String>> watchHints() => Stream.value(const <String>[]);

  @override
  Future<SendOutcome> send(
    String text, {
    bool heard = false,
    String? replaces,
  }) async => SendOutcome.answered;

  @override
  Future<void> cancel() async {}

  @override
  Future<void> confirm(String cardId) async {}

  @override
  Future<void> reject(String cardId) async {}

  @override
  Future<UndoAnswer> undo(String cardId) async => UndoAnswer.gone;

  @override
  Future<void> clearChat() async {}

  @override
  Future<DeletedMessages> deleteMessages(Set<String>? ids) async =>
      const DeletedMessages(0);

  @override
  Future<void> restoreMessages(DeletedMessages deleted) async {}

  @override
  Future<PhotoReadiness> photoReadiness() async => PhotoReadiness.needsKey;

  @override
  Future<PhotoAnswer> readPhoto(Uint8List bytes, PhotoSubject subject) async =>
      const PhotoCancelled();

  @override
  void cancelPhoto() {}

  @override
  Future<AddedHandle> addMeal(FoodFound food, MealSlot slot) async =>
      throw UnimplementedError('not used by shell tests');

  @override
  Future<AddedHandle> addReceipt(ReceiptFound receipt) async =>
      throw UnimplementedError('not used by shell tests');

  @override
  Future<UndoAnswer> undoAdded(AddedHandle handle) async => UndoAnswer.gone;
}

/// A voice that never hears anything.
class SilentVoice implements Voice {
  @override
  Stream<VoiceEvent> listen() => const Stream<VoiceEvent>.empty();

  @override
  Future<void> finish() async {}

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stopSpeaking() async {}
}

/// Secure storage kept in memory.
class MemorySecrets implements SecretStore {
  final Map<String, String> data = <String, String>{};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

/// Key storage kept in memory.
class MemoryKeys implements KeyStore {
  final Map<String, String> saved = <String, String>{};

  @override
  List<KeyProviderInfo> get providers => keyProviderCatalog;

  @override
  Future<Map<String, String>> savedKeys() async => Map.of(saved);

  @override
  Future<KeySaveResult> save(String providerId, String key) async {
    final String last4 = key.substring(key.length - 4);
    saved[providerId] = last4;
    return KeySaved(last4);
  }

  @override
  Future<void> remove(String providerId) async => saved.remove(providerId);

  @override
  Future<bool> test(String providerId) async => saved.containsKey(providerId);
}

/// The clock every shell test uses: 22 Dec 2025, 09:00 UTC.
Env shellEnvData({DateTime? now}) =>
    Env(now: now ?? DateTime.utc(2025, 12, 22, 9));

/// Builds every port over [data]. Services that touch the platform get fakes,
/// and the update check fails on purpose so the guard is exercised.
ShellEnv buildShellEnv(
  Env data, {
  FakeGateway? gateway,
  FakeTimerGateway? timerGateway,
  MemoryKeys? keys,
  QuietAssistant? assistant,
  AuroraUpdatesPort? updates,
  FakePermissions? permissions,
  void Function(String where, Object error)? onError,
  Duration calendarEvery = const Duration(minutes: 5),
  DeviceZone? deviceZone,
  OwnServiceStore? ownServices,
  OnlineAccount? online,
}) {
  final AppClock clock = data.ctx;
  final StreamController<void> zoneChanges = StreamController<void>.broadcast();
  final FakeGateway alarms = gateway ?? FakeGateway();
  final AuroraUpdatesPort port = updates ?? AuroraUpdatesPort();
  final FakePermissions perms = permissions ?? FakePermissions();
  final ReminderSync reminderSync = ReminderSync(
    db: data.db,
    ctx: clock,
    gateway: alarms,
  );
  final FakeTimerGateway timerAlarms = timerGateway ?? FakeTimerGateway();
  final TimerSync timerSync = TimerSync(
    db: data.db,
    ctx: clock,
    gateway: timerAlarms,
  );
  final CalendarSync calendarSync = CalendarSync(
    db: data.db,
    ctx: clock,
    native: FakeCalendarNative(const <NativeCalendar>[]),
  );
  final AuroraServices services = AuroraServices(
    db: data.db,
    ctx: clock,
    updates: port,
    onError: onError,
    reminders: reminderSync,
    timers: timerSync,
    calendar: calendarSync,
    steps: StepsSync(
      db: data.db,
      ctx: clock,
      native: FakeStepsNative()..sensor = false,
    ),
    scheduler: CheckInScheduler(host: FakeJobHost()),
    permissions: perms,
    createUpdates: () async => throw StateError('no update check in tests'),
    deviceZone: deviceZone ?? () async => 'UTC',
    calendarEvery: calendarEvery,
    onZoneChanged: () => zoneChanges.add(null),
  );
  final MemoryKeys store = keys ?? MemoryKeys();
  return ShellEnv(
    zoneChanges: zoneChanges,
    db: data.db,
    clock: clock,
    services: services,
    keys: store,
    ownServices: ownServices,
    voice: SilentVoice(),
    assistant: assistant ?? QuietAssistant(),
    updates: port,
    calendars: AuroraCalendarsPort(db: data.db, ctx: clock, sync: calendarSync),
    reminders: AuroraRemindersPort(permissions: perms, gateway: alarms),
    online: online,
    data: AuroraDataPort(
      db: data.db,
      ctx: clock,
      keys: store,
      cancelAlarms: () async {},
      afterRestore: () async {
        try {
          await services.syncReminders();
        } catch (_) {}
        try {
          await services.syncTimers(force: true);
        } catch (_) {}
        try {
          await services.syncCalendar(force: true);
        } catch (_) {}
      },
    ),
  );
}

/// Settles the tree without waiting for the 5 second toast.
Future<void> settle(WidgetTester tester) async {
  for (int i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// A tall surface like a phone in portrait.
void useTallPhone(WidgetTester tester, {double width = 390}) {
  tester.view.physicalSize = Size(width, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// A [KeyVault] over memory, with a transport that is never used by the
/// tests that do not reach the network.
KeyVault memoryVault() => KeyVault(
  store: MemorySecrets(),
  transport: AiTransport(client: http.Client()),
);

/// Lets real async work finish (drift queries, settings streams), then
/// settles the tree. Needed after a tap that reads the database.
Future<void> flush(WidgetTester tester) async {
  for (int i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await settle(tester);
  }
}

/// Waits in real time, up to [timeout], until [finder] matches something.
Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final Stopwatch watch = Stopwatch()..start();
  while (finder.evaluate().isEmpty && watch.elapsed < timeout) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await settle(tester);
  }
}
