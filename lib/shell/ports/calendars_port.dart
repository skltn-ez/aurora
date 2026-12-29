/// The Calendar pane's port. Google, Outlook and the phone's own calendar all
/// come through Android's calendar provider, matched by account type. A
/// provider is connected only when the stored choice, the calendar access and
/// an account on the phone all agree.
library;

import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/platform/calendar/calendar.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/ui/settings/settings_services.dart';

/// [CalendarsPort] over the calendar sync and the phone's permission.
final class AuroraCalendarsPort implements CalendarsPort {
  AuroraCalendarsPort({
    required this.db,
    required this.ctx,
    required this.sync,
    CalendarPermissions? permissions,
  }) : _permissions = permissions ?? CalendarPermissions();

  final AuroraDatabase db;
  final AppClock ctx;
  final CalendarSync sync;
  final CalendarPermissions _permissions;

  late final SettingsRepository _settings = SettingsRepository(db, ctx);

  /// Set to 'true' by a failed sync, 'false' by a good one.
  static const String syncFailedKey = ShellKeys.calendarSyncFailed;

  @override
  bool get isAvailable => true;

  @override
  List<CalendarProviderInfo> get providers => calendarProviderCatalog;

  // ---- reading -----------------------------------------------------------

  static List<String> _idsOf(String? raw) => <String>[
    for (final String id in (raw ?? '').split(','))
      if (id.trim().isNotEmpty) id.trim(),
  ];

  /// The chosen calendar ids: a JSON list, empty when nothing is set.
  static List<String> _selectionOf(String? raw) {
    if (raw == null || raw.isEmpty) return const <String>[];
    try {
      final Object? list = jsonDecode(raw);
      if (list is! List) return const <String>[];
      return <String>[for (final Object? id in list) '$id'];
    } catch (_) {
      return const <String>[];
    }
  }

  Future<CalendarAccess> _access() async {
    try {
      return (await _permissions.state()) == 'granted'
          ? CalendarAccess.granted
          : CalendarAccess.denied;
    } catch (_) {
      return CalendarAccess.denied;
    }
  }

  /// Every calendar on the phone; empty when the provider cannot be read.
  Future<List<NativeCalendar>> _phoneCalendars() async {
    try {
      return await sync.native.listCalendars();
    } catch (_) {
      return const <NativeCalendar>[];
    }
  }

  static CalendarChoice _choiceOf(NativeCalendar c) => CalendarChoice(
    color: c.color,
    id: c.id,
    providerId: calendarProviderOf(c.accountType),
    name: c.displayName,
    account: c.accountName,
    writable: c.writable,
    primary: c.primary,
    visible: c.visible,
  );

  Future<List<String>> _connected() async =>
      _idsOf(await _settings.getString(ShellKeys.calendarConnected));

  Future<CalendarPaneState> _paneState(Map<String, Setting> settings) async {
    final CalendarAccess access = await _access();
    final List<String> stored = _idsOf(
      SettingsRepository.stringOf(settings, ShellKeys.calendarConnected),
    );
    final List<CalendarChoice> phone = access == CalendarAccess.granted
        ? <CalendarChoice>[
            for (final c in await _phoneCalendars()) _choiceOf(c),
          ]
        : <CalendarChoice>[];
    final Set<String> present = <String>{for (final c in phone) c.providerId};
    final List<String> connected = <String>[
      for (final String id in stored)
        if (present.contains(id)) id,
    ];
    final List<CalendarChoice> calendars = <CalendarChoice>[
      for (final CalendarChoice c in phone)
        if (connected.contains(c.providerId)) c,
    ];
    final Set<String> calendarIds = <String>{for (final c in calendars) c.id};
    final Set<String> selected = <String>{
      for (final String id in _selectionOf(
        SettingsRepository.stringOf(settings, calendarSelectionKey),
      ))
        if (calendarIds.contains(id)) id,
    };
    final String storedHome =
        SettingsRepository.stringOf(settings, SettingKeys.calendarHome) ?? '';
    final bool homeOk = calendars.any(
      (CalendarChoice c) =>
          c.id == storedHome && c.writable && selected.contains(c.id),
    );
    return CalendarPaneState(
      access: access,
      connected: connected,
      calendars: calendars,
      selected: selected,
      home: homeOk ? storedHome : null,
      way:
          SettingsRepository.stringOf(settings, SettingKeys.calendarSyncWay) ??
          'both',
      lastGoodSync: DateTime.tryParse(
        SettingsRepository.stringOf(settings, ShellKeys.calendarLastSync) ?? '',
      ),
      syncFailed:
          SettingsRepository.stringOf(settings, syncFailedKey) == 'true',
    );
  }

  @override
  Stream<CalendarPaneState> watchPane() => _settings.watchAll().asyncMap(
    (Map<String, Setting> settings) => _paneState(settings),
  );

  @override
  Stream<List<String>> watchConnected() =>
      watchPane().map((CalendarPaneState s) => s.connected);

  @override
  Stream<DateTime?> watchLastSync() =>
      _settings.watchAll().map((Map<String, Setting> all) {
        final String? raw = SettingsRepository.stringOf(
          all,
          ShellKeys.calendarLastSync,
        );
        return raw == null ? null : DateTime.tryParse(raw);
      });

  // ---- access ------------------------------------------------------------

  @override
  Future<CalendarAccessResult> requestAccess() async {
    try {
      return (await _permissions.requestAccess()) == 'granted'
          ? CalendarAccessResult.granted
          : CalendarAccessResult.refused;
    } catch (_) {
      return CalendarAccessResult.refused;
    }
  }

  @override
  Future<void> openSettings() async {
    try {
      await _permissions.openSettings();
    } catch (_) {
      // Nothing to open: the sheet keeps its message.
    }
  }

  @override
  Future<List<CalendarChoice>> accountsOf(String providerId) async {
    if (await _access() != CalendarAccess.granted) {
      return const <CalendarChoice>[];
    }
    final List<CalendarChoice> mine = <CalendarChoice>[
      for (final NativeCalendar c in await _phoneCalendars())
        if (calendarProviderOf(c.accountType) == providerId) _choiceOf(c),
    ];
    // The main calendar first, then by name, so the default is easy to see.
    mine.sort((CalendarChoice a, CalendarChoice b) {
      if (a.primary != b.primary) return a.primary ? -1 : 1;
      return a.name.compareTo(b.name);
    });
    return mine;
  }

  // ---- connecting --------------------------------------------------------

  Future<void> _writeConnected(List<String> ids) =>
      _settings.setString(ShellKeys.calendarConnected, ids.join(','));

  Future<void> _writeSelection(Iterable<String> ids) =>
      _settings.setString(calendarSelectionKey, jsonEncode(ids.toList()));

  /// With 'both', keeps the home calendar only while it is a chosen, writable
  /// calendar. Otherwise it moves to the primary writable one, or clears.
  Future<void> _ensureHome(Set<String> selected) async {
    final String way =
        await _settings.getString(SettingKeys.calendarSyncWay) ?? 'both';
    if (way != 'both') return;
    final String current =
        await _settings.getString(SettingKeys.calendarHome) ?? '';
    final List<NativeCalendar> writable = <NativeCalendar>[
      for (final NativeCalendar c in await _phoneCalendars())
        if (selected.contains(c.id) && c.writable) c,
    ];
    if (writable.any((NativeCalendar c) => c.id == current)) return;
    NativeCalendar? pick;
    for (final NativeCalendar c in writable) {
      if (c.primary) {
        pick = c;
        break;
      }
    }
    pick ??= writable.isEmpty ? null : writable.first;
    await _settings.setString(
      SettingKeys.calendarHome,
      pick?.id ?? '',
      valueName: _nameOf(pick),
    );
  }

  static String? _nameOf(NativeCalendar? c) {
    final String name = c?.displayName.trim() ?? '';
    return name.isEmpty ? null : name;
  }

  @override
  Future<bool> connect(
    String providerId, {
    required String way,
    required Set<String> selected,
    String? home,
  }) async {
    if (await _access() != CalendarAccess.granted) return false;
    final List<CalendarChoice> mine = await accountsOf(providerId);
    if (mine.isEmpty) return false;
    final Set<String> chosen = <String>{
      for (final CalendarChoice c in mine)
        if (selected.contains(c.id)) c.id,
    };
    if (chosen.isEmpty) return false;

    final List<String> connected = await _connected();
    if (!connected.contains(providerId)) {
      await _writeConnected(<String>[...connected, providerId]);
    }
    final Set<String> all = <String>{
      ..._selectionOf(await _settings.getString(calendarSelectionKey)),
      ...chosen,
    };
    await _writeSelection(all);
    await _settings.setString(SettingKeys.calendarSyncWay, way);
    if (way == 'both') {
      final bool homeChosen =
          home != null &&
          mine.any(
            (CalendarChoice c) =>
                c.id == home && c.writable && chosen.contains(c.id),
          );
      if (homeChosen) {
        final String name = mine
            .firstWhere((CalendarChoice c) => c.id == home)
            .name
            .trim();
        await _settings.setString(
          SettingKeys.calendarHome,
          home,
          valueName: name.isEmpty ? null : name,
        );
      }
      await _ensureHome(all);
    }
    await syncNow();
    return true;
  }

  @override
  Future<bool> disconnect(String providerId) async {
    final List<String> connected = await _connected();
    if (!connected.contains(providerId)) return false;
    // Without access the provider's calendars cannot be told apart, so
    // nothing is forgotten and the connection is kept.
    if (await _access() != CalendarAccess.granted) return false;
    final Set<String> mine = <String>{
      for (final CalendarChoice c in await accountsOf(providerId)) c.id,
    };
    await _writeConnected(<String>[...connected]..remove(providerId));
    await _writeSelection(
      _selectionOf(await _settings.getString(calendarSelectionKey))
          .where((String id) => !mine.contains(id)),
    );
    final String home =
        await _settings.getString(SettingKeys.calendarHome) ?? '';
    if (mine.contains(home)) {
      await _settings.setString(SettingKeys.calendarHome, '');
    }
    await sync.forgetCalendars(mine);
    return true;
  }

  // ---- the pane's switches -------------------------------------------------

  @override
  Future<void> setCalendarOn(String calendarId, bool on) async {
    final Set<String> selected = <String>{
      ..._selectionOf(await _settings.getString(calendarSelectionKey)),
    };
    if (on) {
      selected.add(calendarId);
    } else {
      selected.remove(calendarId);
    }
    await _writeSelection(selected);
    if (on) {
      await _ensureHome(selected);
      return;
    }
    final String home =
        await _settings.getString(SettingKeys.calendarHome) ?? '';
    if (home == calendarId) {
      await _settings.setString(SettingKeys.calendarHome, '');
    }
    await _ensureHome(selected);
    await sync.forgetCalendars(<String>{calendarId});
  }

  @override
  Future<void> setHome(String calendarId) async {
    final Set<String> selected = <String>{
      ..._selectionOf(await _settings.getString(calendarSelectionKey)),
    };
    for (final NativeCalendar c in await _phoneCalendars()) {
      if (c.id != calendarId || !c.writable || !selected.contains(c.id)) {
        continue;
      }
      await _settings.setString(
        SettingKeys.calendarHome,
        calendarId,
        valueName: _nameOf(c),
      );
      return;
    }
  }

  @override
  Future<void> setWay(String way) async {
    await _settings.setString(SettingKeys.calendarSyncWay, way);
    if (way != 'both') return;
    await _ensureHome(<String>{
      ..._selectionOf(await _settings.getString(calendarSelectionKey)),
    });
  }

  // ---- syncing -------------------------------------------------------------

  @override
  Future<bool> syncNow() async {
    if ((await _connected()).isEmpty) return false;
    // Without access nothing can be read, so nothing is synced, and that is
    // not a failed sync: the pane already shows the provider as not connected.
    if (await _access() != CalendarAccess.granted) return false;
    try {
      final CalendarSyncReport report = await sync.sync();
      if (report.errors.isNotEmpty) {
        await _markFailed();
        return false;
      }
      await _settings.setString(
        ShellKeys.calendarLastSync,
        ctx.now().toUtc().toIso8601String(),
      );
      await _settings.setString(syncFailedKey, 'false');
      return true;
    } catch (_) {
      await _markFailed();
      return false;
    }
  }

  Future<void> _markFailed() => _settings.setString(syncFailedKey, 'true');
}
