/// Everything the browser screens read, wired over one connected phone.
///
/// This is the browser's counterpart to `ShellEnv`: the database, assistant,
/// clock and calendars come from the session, and every part that belongs to
/// the phone gets an honest "not here" port.
library;

import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:aurora/ui/photo/photo_ports.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/today/calendar_names.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';

import 'session.dart';
import 'web_photo_picker.dart';

/// The live session. It is swapped for a new one after every reconnect, and
/// everything that watches it (or the database) then reads again.
final browserSessionProvider = Provider<BrowserSession>(
  (Ref ref) => throw UnimplementedError('override browserSessionProvider'),
);

/// No microphone or reading aloud in a browser tab.
final class BrowserVoice implements Voice {
  const BrowserVoice();

  @override
  Stream<VoiceEvent> listen() => const Stream<VoiceEvent>.empty();

  @override
  Future<void> finish() async {}

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stopSpeaking() async {}
}

/// The browser's wired parts for one live session.
final class BrowserEnv {
  BrowserEnv({
    required this.session,
    required this.link,
    BrowserPhotoPicker? picker,
    this.voice = const BrowserVoice(),
    this.keys = const UnavailableKeyStore(),
    this.updates = const UnavailableUpdatesPort(),
    this.reminders = const UnavailableRemindersPort(),
    this.calendars = const UnavailableCalendarsPort(),
    this.data = const UnavailableDataPort(),
    this.ownServices = const UnavailableOwnServicesPort(),
  }) : picker = picker ?? BrowserPhotoPicker();

  final BrowserSession session;
  final BrowserLink? link;
  final BrowserPhotoPicker picker;
  final Voice voice;
  final KeyStore keys;
  final UpdatesPort updates;
  final RemindersPort reminders;
  final CalendarsPort calendars;
  final DataPort data;
  final OwnServicesPort ownServices;

  AuroraDatabase get db => session.db;
  AppClock get clock => session.clock;

  /// Every provider the browser overrides for its screens.
  List<Override> get overrides => <Override>[
    browserSessionProvider.overrideWithValue(session),
    databaseProvider.overrideWithValue(session.db),
    appClockProvider.overrideWithValue(session.clock),
    assistantProvider.overrideWithValue(session.assistant),
    voiceProvider.overrideWithValue(voice),
    keyStoreProvider.overrideWithValue(keys),
    ownServicesPortProvider.overrideWithValue(ownServices),
    updatesPortProvider.overrideWithValue(updates),
    remindersPortProvider.overrideWithValue(reminders),
    calendarsPortProvider.overrideWithValue(calendars),
    calendarWritesEnabledProvider.overrideWithValue(false),
    calendarNamesProvider.overrideWith(
      (Ref ref) => ref
          .watch(browserSessionProvider)
          .calendars
          .map(
            (List<SessionCalendar> list) => <String, String>{
              for (final SessionCalendar c in list) c.id: c.name,
            },
          ),
    ),
    calendarColorsProvider.overrideWith(
      (Ref ref) => ref
          .watch(browserSessionProvider)
          .calendars
          .map(
            (List<SessionCalendar> list) => <String, int>{
              for (final SessionCalendar c in list)
                if (c.color != null) c.id: c.color!,
            },
          ),
    ),
    dataPortProvider.overrideWithValue(data),
    photoPickerProvider.overrideWithValue(picker),
    browserLinkProvider.overrideWithValue(link),
  ];

  /// Puts the screens under a scope with every provider the browser has.
  Widget scope({required Widget child}) =>
      ProviderScope(overrides: overrides, child: child);
}
