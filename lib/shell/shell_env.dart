/// Everything the shell needs, built once. [ShellEnv.create] wires the real
/// ports; tests build the same object with fakes. The app overrides the
/// providers from this object, so screens never construct services.
library;

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/engine.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:aurora/shell/ports/calendars_port.dart';
import 'package:aurora/shell/ports/data_port.dart';
import 'package:aurora/shell/ports/key_store_port.dart';
import 'package:aurora/shell/ports/reminders_port.dart';
import 'package:aurora/shell/ports/updates_port.dart';
import 'package:aurora/shell/ports/voice_switch.dart';
import 'package:aurora/shell/services.dart';
import 'package:aurora/ui/settings/settings_services.dart';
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
  });

  final AuroraDatabase db;
  final AppClock clock;
  final AuroraServices services;
  final KeyStore keys;
  final Voice voice;
  final Assistant assistant;
  final AuroraUpdatesPort updates;
  final CalendarsPort calendars;
  final RemindersPort reminders;
  final DataPort data;

  /// The real wiring: keys in secure storage, the phone's voice, the
  /// assistant engine over the repositories, and the device's time zone.
  static Future<ShellEnv> create({
    required AuroraDatabase db,
    required AppClock clock,
    DeviceZone? deviceZone,
  }) async {
    final SettingsRepository settings = SettingsRepository(db, clock);
    final AuroraUpdatesPort updates = AuroraUpdatesPort();
    final AuroraServices services = AuroraServices(
      db: db,
      ctx: clock,
      updates: updates,
      deviceZone: deviceZone,
    );
    final KeyVault vault = KeyVault(
      store: FlutterSecretStore(),
      transport: AiTransport(client: http.Client()),
    );
    final AuroraKeyStore keys = AuroraKeyStore(vault);
    final RemoteAgent remote = RemoteAgent(
      vault: vault,
      transport: AiTransport(client: http.Client()),
      quality: answerQualityFromSetting(
        await settings.getString(SettingKeys.answerQuality),
      ),
      keyFallback: await settings.getBool(
        SettingKeys.keyFallback,
        fallback: true,
      ),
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
    );
    final SwitchingVoice voice = SwitchingVoice(
      choice: () async => voiceServiceFromSetting(
        await settings.getString(kVoiceServiceSetting),
      ),
      vault: vault,
    );
    return ShellEnv(
      db: db,
      clock: clock,
      services: services,
      keys: keys,
      voice: voice,
      assistant: assistant,
      updates: updates,
      calendars: AuroraCalendarsPort(
        db: db,
        ctx: clock,
        sync: services.calendar,
      ),
      reminders: AuroraRemindersPort(),
      data: AuroraDataPort(db: db, ctx: clock, keys: keys),
    );
  }
}

/// The wired [ShellEnv]. Overridden at the root of the app.
final shellEnvProvider = Provider<ShellEnv>(
  (ref) => throw UnimplementedError('override shellEnvProvider'),
);

/// Puts the screens under a [ProviderScope] bound to [env]: every provider a
/// page reads is overridden with the wired part.
Widget shellScope({required ShellEnv env, required Widget child}) =>
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.clock),
        assistantProvider.overrideWithValue(env.assistant),
        voiceProvider.overrideWithValue(env.voice),
        keyStoreProvider.overrideWithValue(env.keys),
        updatesPortProvider.overrideWithValue(env.updates),
        remindersPortProvider.overrideWithValue(env.reminders),
        calendarsPortProvider.overrideWithValue(env.calendars),
        dataPortProvider.overrideWithValue(env.data),
        shellEnvProvider.overrideWithValue(env),
      ],
      child: child,
    );
