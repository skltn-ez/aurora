/// Everything the shell needs, built once. [ShellEnv.create] wires the real
/// ports; tests build the same object with fakes. The app overrides the
/// providers from this object, so screens never construct services.
library;

import 'dart:async';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/engine.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/online/online_config.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/online/phone/online_phone.dart';
import 'package:aurora/platform/calendar/calendar.dart';
import 'package:aurora/platform/computer_service/computer_service.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:aurora/shell/computer_link.dart';
import 'package:aurora/shell/ports/calendars_port.dart';
import 'package:aurora/shell/ports/data_port.dart';
import 'package:aurora/shell/ports/key_store_port.dart';
import 'package:aurora/shell/ports/own_services_port.dart';
import 'package:aurora/shell/ports/reminders_port.dart';
import 'package:aurora/shell/ports/updates_port.dart';
import 'package:aurora/shell/ports/voice_switch.dart';
import 'package:aurora/shell/services.dart';
import 'package:aurora/ui/photo/photo_reader_provider.dart';
import 'package:aurora/ui/settings/keys_pane.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/today/calendar_names.dart';
import 'package:aurora/ui/today/event_details.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

/// The shell's wired parts.
final class ShellEnv {
  ShellEnv({
    required this.db,
    required this.clock,
    required this.services,
    required this.keys,
    required this.voice,
    required this.assistant,
    required this.updates,
    required this.calendars,
    required this.reminders,
    required this.data,
    StreamController<void>? zoneChanges,
    this.clients = const <http.Client>[],
    this.switchingVoice,
    this.ownServices,
    this.computerLink,
    this.computerKeeper,
    this.online,
    OwnServicesPort? ownServicesPort,
  }) : _zoneChanges = zoneChanges ?? StreamController<void>.broadcast(),
       ownServicesPort = ownServicesPort ?? const UnavailableOwnServicesPort();

  final AuroraDatabase db;
  final AppClock clock;
  final AuroraServices services;
  final KeyStore keys;
  final OwnServiceStore? ownServices;
  final OwnServicesPort ownServicesPort;
  final Voice voice;
  final Assistant assistant;
  final AuroraUpdatesPort updates;
  final CalendarsPort calendars;
  final RemindersPort reminders;
  final DataPort data;

  /// "Use on your computer". Null when this build has no browser version.
  final ComputerLink? computerLink;
  final ComputerServiceKeeper? computerKeeper;

  /// Aurora online. Null when this build has no service.
  final OnlineAccount? online;

  final StreamController<void> _zoneChanges;
  final List<http.Client> clients;
  final SwitchingVoice? switchingVoice;
  bool _disposed = false;

  /// True once [dispose] has run.
  bool get isDisposed => _disposed;

  /// Fires once when the device's time zone changes. The app then builds a
  /// new environment with the new zone and closes this one.
  Stream<void> get zoneChanges => _zoneChanges.stream;

  /// Stops the background work and closes the database, the HTTP clients and
  /// the voice client. Safe to call twice. Nothing writes after this.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    // First, so no browser writes to a database that is closing.
    await computerLink?.turnOff();
    await computerKeeper?.close();
    await services.dispose();
    final OnlineAccount? account = online;
    if (account is OnlinePhone) {
      final OnlinePhone phone = account as OnlinePhone;
      await phone.dispose();
    }
    final Assistant engine = assistant;
    if (engine is AssistantEngine) await engine.dispose();
    switchingVoice?.dispose();
    for (final http.Client client in clients) {
      client.close();
    }
    await _zoneChanges.close();
    await db.close();
  }

  /// The real wiring: keys in secure storage, the phone's voice, the
  /// assistant engine over the repositories, and the device's time zone.
  static Future<ShellEnv> create({
    required AuroraDatabase db,
    required AppClock clock,
    DeviceZone? deviceZone,
  }) async {
    final SettingsRepository settings = SettingsRepository(db, clock);
    final AuroraUpdatesPort updates = AuroraUpdatesPort();
    final StreamController<void> zoneChanges =
        StreamController<void>.broadcast();
    final AuroraServices services = AuroraServices(
      db: db,
      ctx: clock,
      updates: updates,
      deviceZone: deviceZone,
      onZoneChanged: () {
        if (!zoneChanges.isClosed) zoneChanges.add(null);
      },
    );
    final http.Client aiClient = http.Client();
    final AiTransport aiTransport = AiTransport(client: aiClient);
    final KeyVault vault = KeyVault(
      store: FlutterSecretStore(),
      transport: aiTransport,
    );
    final AuroraKeyStore keys = AuroraKeyStore(vault);
    final RemoteAgent remote = RemoteAgent(
      vault: vault,
      transport: aiTransport,
      options: () =>
          remoteOptionsFrom(settings, ownServices: vault.ownServices),
    );
    final AssistantEngine assistant = AssistantEngine(
      db: db,
      ctx: clock,
      remote: remote,
      settings: settings,
      chat: ChatRepository(db, clock),
      tasks: TaskRepository(db, clock),
      habits: HabitRepository(db, clock),
      food: FoodRepository(db, clock),
      money: MoneyRepository(db, clock, settings),
      calendar: CalendarRepository(db, clock),
      memory: MemoryRepository(db, clock),
      history: HistoryRepository(db, clock),
      groups: GroupRepository(db, clock),
    );
    final SwitchingVoice voice = SwitchingVoice(
      setting: () => settings.getString(kVoiceServiceSetting),
      ownVoiceSetting: () => settings.getBool(SettingKeys.readAloudOwnVoice),
      vault: vault,
    );
    final AuroraOwnServicesPort ownServicesPort = AuroraOwnServicesPort(
      store: vault.ownServices,
      tester: OwnServiceTester(
        transport: aiTransport,
        store: vault.ownServices,
      ),
      settings: settings,
    );
    final AuroraCalendarsPort calendars = AuroraCalendarsPort(
      db: db,
      ctx: clock,
      sync: services.calendar,
    );
    final ComputerLink? computerLink = await openComputerLink(
      db: db,
      settings: settings,
      ai: remote,
      calendars: calendars,
    );
    final PhoneOnlineAccount? online = onlineConfigured
        ? PhoneOnlineAccount(
            db: db,
            clock: clock,
            store: const FlutterOnlineSecretStore(),
            deviceName: await onlineDeviceName(),
          )
        : null;
    return ShellEnv(
      db: db,
      clock: clock,
      services: services,
      keys: keys,
      voice: voice,
      assistant: assistant,
      updates: updates,
      calendars: calendars,
      computerLink: computerLink,
      computerKeeper: computerLink == null
          ? null
          : (ComputerServiceKeeper(link: computerLink)..start()),
      online: online,
      reminders: AuroraRemindersPort(),
      data: OwnServicesDataPort(
        inner: AuroraDataPort(
          db: db,
          ctx: clock,
          keys: keys,
          afterRestore: () async {
            // The same calls the services table watches make after data
            // changes: reminders are replanned and the phone calendar is read
            // again, since a restore clears the local events.
            try {
              await services.syncReminders();
            } catch (_) {
              // A failed reminder plan must not skip the timer sync.
            }
            try {
              await services.syncTimers(force: true);
            } catch (_) {
              // The timers are synced again on resume or the next change.
            }
            try {
              await services.syncCalendar(force: true);
            } catch (_) {
              // The calendar is read again on resume or the next change.
            }
          },
        ),
        ownServices: vault.ownServices,
      ),
      zoneChanges: zoneChanges,
      clients: <http.Client>[aiClient],
      switchingVoice: voice,
      ownServices: vault.ownServices,
      ownServicesPort: ownServicesPort,
    );
  }
}

/// Reads the agent settings as they are now. "Built in" (or no choice) means
/// no service is called at all. A saved own service is named by its id
/// (`own_...`); an id that no longer exists behaves like "Built in".
Future<RemoteOptions> remoteOptionsFrom(
  SettingsRepository settings, {
  OwnServiceStore? ownServices,
}) async {
  final String agent =
      await settings.getString(kPreferredAgentSetting) ?? 'builtin';
  final AnswerQuality quality = answerQualityFromSetting(
    await settings.getString(SettingKeys.answerQuality),
  );
  final bool keyFallback = await settings.getBool(
    SettingKeys.keyFallback,
    fallback: true,
  );
  if (agent.startsWith('own_')) {
    final bool saved =
        ownServices != null && await ownServices.findById(agent) != null;
    return RemoteOptions(
      quality: quality,
      keyFallback: keyFallback,
      preferred: saved ? AiService.own : null,
      builtIn: !saved,
      ownServiceId: saved ? agent : null,
    );
  }
  AiService? service;
  for (final AiService s in AiService.values) {
    if (s.name == agent) service = s;
  }
  return RemoteOptions(
    quality: quality,
    keyFallback: keyFallback,
    preferred: service,
    builtIn: service == null,
  );
}

/// The data port the Your data pane uses. "Delete everything" also removes
/// the saved own services, which live in secure storage beside the keys
/// rather than in the database, and then runs [inner]'s own delete.
final class OwnServicesDataPort implements DataPort {
  OwnServicesDataPort({required this.inner, required this.ownServices});

  final DataPort inner;
  final OwnServiceStore ownServices;

  @override
  bool get isAvailable => inner.isAvailable;

  @override
  Future<ExportOutcome> exportFile() => inner.exportFile();

  @override
  Future<String?> pickCopy() => inner.pickCopy();

  @override
  RestorePreview previewCopy(String json) => inner.previewCopy(json);

  @override
  Future<void> putBack(String json) => inner.putBack(json);

  @override
  Future<bool> deleteEverything() async {
    bool cleared;
    try {
      await ownServices.clear();
      cleared = true;
    } catch (_) {
      cleared = false;
    }
    final bool deleted = await inner.deleteEverything();
    return cleared && deleted;
  }
}

/// The wired [ShellEnv]. Overridden at the root of the app.
final shellEnvProvider = Provider<ShellEnv>(
  (ref) => throw UnimplementedError('override shellEnvProvider'),
);

/// Reads the notes and the repeat rule of one event. Null when the event is
/// gone, sits in another calendar now, or the calendar can't be read.
Future<EventDetails?> readEventDetails(
  CalendarNative native,
  EventDetailsKey key,
) async {
  final int? id = CalendarSync.eventIdOf(key.externalId);
  if (id == null || id <= 0) return null;
  try {
    final NativeEventInstance? event = await native.readEvent(id);
    if (event == null || event.calendarId != key.source) return null;
    return EventDetails(
      notes: plainNotes(event.description),
      repeats: repeatText(event.rrule),
    );
  } catch (_) {
    // No calendar permission: the sheet still shows what Aurora has.
    return null;
  }
}

/// Puts the screens under a [ProviderScope] bound to [env]: every provider a
/// page reads is overridden with the wired part.
Widget shellScope({
  required ShellEnv env,
  required Widget child,
}) => ProviderScope(
  overrides: [
    databaseProvider.overrideWithValue(env.db),
    appClockProvider.overrideWithValue(env.clock),
    assistantProvider.overrideWithValue(env.assistant),
    voiceProvider.overrideWithValue(env.voice),
    keyStoreProvider.overrideWithValue(env.keys),
    ownServicesPortProvider.overrideWithValue(env.ownServicesPort),
    if (env.ownServices != null)
      savedOwnServicesProvider.overrideWithValue(
        () async => env.ownServices!.list(),
      ),
    updatesPortProvider.overrideWithValue(env.updates),
    remindersPortProvider.overrideWithValue(env.reminders),
    calendarsPortProvider.overrideWithValue(env.calendars),
    // The one switch for calendar writing (services.dart); the screens
    // hide the writing choices while it is off.
    calendarWritesEnabledProvider.overrideWithValue(calendarWritesEnabled),
    // Calendar id to name, from the names the calendars port knows.
    calendarNamesProvider.overrideWith(
      (Ref ref) => env.calendars.watchPane().map(
        (CalendarPaneState s) => <String, String>{
          for (final CalendarChoice c in s.calendars) c.id: c.name,
        },
      ),
    ),
    calendarColorsProvider.overrideWith(
      (Ref ref) => env.calendars.watchPane().map(
        (CalendarPaneState s) => <String, int>{
          for (final CalendarChoice c in s.calendars) c.id: ?c.color,
        },
      ),
    ),
    // Notes and repeats of one event, read from the phone when it is opened.
    eventDetailsProvider.overrideWith(
      (Ref ref, EventDetailsKey key) =>
          readEventDetails(MethodChannelCalendarNative(), key),
    ),
    dataPortProvider.overrideWithValue(env.data),
    computerLinkProvider.overrideWithValue(env.computerLink),
    if (env.online != null) onlineAccountProvider.overrideWithValue(env.online),
    shellEnvProvider.overrideWithValue(env),
  ],
  child: child,
);
