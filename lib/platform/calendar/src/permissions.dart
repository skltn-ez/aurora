/// Calendar permission for the settings UI and the sync. The request goes
/// through package:permission_handler, which returns the answer the user gave.
/// On Android that is READ_CALENDAR and WRITE_CALENDAR asked together.
library;

import 'package:permission_handler/permission_handler.dart';

/// What the calendar permission check and request need from the OS.
abstract interface class CalendarPermissionSource {
  /// 'granted' or 'denied', read now.
  Future<String> current();

  /// Shows the system prompt and returns the answer: 'granted' or 'denied'.
  Future<String> request();

  /// Opens this app's permission page in the phone's settings.
  Future<void> openSettings();
}

/// permission_handler's calendar permission.
class PermissionHandlerCalendar implements CalendarPermissionSource {
  const PermissionHandlerCalendar();

  @override
  Future<String> current() async =>
      _stateOf(await Permission.calendarFullAccess.status);

  @override
  Future<String> request() async =>
      _stateOf(await Permission.calendarFullAccess.request());

  @override
  Future<void> openSettings() async {
    await openAppSettings();
  }

  static String _stateOf(PermissionStatus status) =>
      status.isGranted ? 'granted' : 'denied';
}

/// Calendar permission state and request, for the settings UI to call. Nothing
/// here runs at startup: the app asks only when the user turns calendars on.
class CalendarPermissions {
  CalendarPermissions([CalendarPermissionSource? source])
    : _source = source ?? const PermissionHandlerCalendar();

  final CalendarPermissionSource _source;

  /// 'granted' or 'denied', as it is now.
  Future<String> state() => _source.current();

  /// Asks for the permission and returns the answer. A dismissed prompt is
  /// 'denied'.
  Future<String> requestAccess() => _source.request();

  /// Opens the app's permission page, where a refused permission can be
  /// turned on.
  Future<void> openSettings() => _source.openSettings();
}
