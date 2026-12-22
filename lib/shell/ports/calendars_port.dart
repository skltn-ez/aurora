/// The Calendar pane's port. Android's calendar provider already holds the
/// user's Google and Outlook accounts once they are added to the phone, so
/// the phone calendar is the one provider this build connects. Google and
/// Outlook stay "Not connected" here and say so.
library;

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

  /// The provider id this build can connect.
  static const String phoneId = 'phone';

  @override
  bool get isAvailable => true;

  @override
  List<CalendarProviderInfo> get providers => calendarProviderCatalog;

  static List<String> _idsOf(String? raw) => <String>[
    for (final String id in (raw ?? '').split(','))
      if (id.trim().isNotEmpty) id.trim(),
  ];

  @override
  Stream<List<String>> watchConnected() => _settings.watchAll().map(
    (Map<String, Setting> all) =>
        _idsOf(SettingsRepository.stringOf(all, ShellKeys.calendarConnected)),
  );

  @override
  Stream<DateTime?> watchLastSync() =>
      _settings.watchAll().map((Map<String, Setting> all) {
        final String? raw = SettingsRepository.stringOf(
          all,
          ShellKeys.calendarLastSync,
        );
        return raw == null ? null : DateTime.tryParse(raw);
      });

  Future<List<String>> _connected() async =>
      _idsOf(await _settings.getString(ShellKeys.calendarConnected));

  Future<void> _write(List<String> ids) =>
      _settings.setString(ShellKeys.calendarConnected, ids.join(','));

  @override
  Future<bool> connect(String providerId, {required String way}) async {
    if (providerId != phoneId) return false;
    final String state = await _permissions.requestAccess();
    if (state != 'granted') return false;
    final List<String> ids = await _connected();
    if (!ids.contains(phoneId)) {
      await _write(<String>[...ids, phoneId]);
    }
    await _settings.setString(SettingKeys.calendarSyncWay, way);
    await syncNow();
    return true;
  }

  @override
  Future<bool> disconnect(String providerId) async {
    final List<String> ids = await _connected();
    if (!ids.contains(providerId)) return false;
    await _write(<String>[...ids]..remove(providerId));
    return true;
  }

  @override
  Future<bool> syncNow() async {
    if ((await _connected()).isEmpty) return false;
    try {
      await sync.sync();
      await _settings.setString(
        ShellKeys.calendarLastSync,
        ctx.now().toUtc().toIso8601String(),
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
