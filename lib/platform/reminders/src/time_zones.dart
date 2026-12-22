/// Real time zone support for Aurora's [ZoneResolver] and [AppClock].
///
/// [TzZoneResolver] answers offset lookups from the IANA tz database bundled
/// in package:timezone (pure Dart, so it also works in tests and in the
/// background isolate that handles notification actions).
library;

import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../data/time.dart';

bool _tzReady = false;

/// Loads the bundled tz database. Idempotent and synchronous; call before any
/// [TzZoneResolver] use (or just use [deviceAppClock], which does it).
///
/// `latest_all` is used rather than `latest` so older zone names and links
/// (e.g. `Asia/Katmandu`) resolve too.
void ensureTimeZonesInitialized() {
  if (_tzReady) return;
  tzdata.initializeTimeZones();
  _tzReady = true;
}

/// [ZoneResolver] backed by package:timezone's IANA database.
///
/// Unknown zone names never silently become UTC: they resolve with the
/// device's own offset at that instant ([deviceZone] when it is known to the
/// database, otherwise the OS local offset), so a stale or unusual zone name
/// cannot take the whole reminder plan down with it.
class TzZoneResolver extends ZoneResolver {
  const TzZoneResolver({this.deviceZone});

  /// The device's IANA zone name, used as the fallback for zones missing
  /// from the database. May be null (then the OS local offset is used).
  final String? deviceZone;

  int _fallbackOffset(DateTime utc) {
    final zone = deviceZone;
    if (zone != null) {
      try {
        return tz
            .getLocation(zone)
            .timeZone(utc.toUtc().millisecondsSinceEpoch)
            .offset
            .inMinutes;
      } on tz.LocationNotFoundException {
        // Fall through to the OS offset.
      }
    }
    return utc.toLocal().timeZoneOffset.inMinutes;
  }

  @override
  int offsetMinutes(String zone, DateTime utc) {
    try {
      return tz
          .getLocation(zone)
          .timeZone(utc.toUtc().millisecondsSinceEpoch)
          .offset
          .inMinutes;
    } on tz.LocationNotFoundException {
      return _fallbackOffset(utc);
    }
  }
}

/// The [AppClock] for this device: local wall clock, the real tz database and
/// the IANA name the OS reports (e.g. `Asia/Kathmandu`).
///
/// [clock] is injectable for tests; on device it is `DateTime.now`.
Future<AppClock> deviceAppClock({Clock? clock}) async {
  ensureTimeZonesInitialized();
  final info = await FlutterTimezone.getLocalTimezone();
  return AppClock(
    clock: clock ?? DateTime.now,
    zones: TzZoneResolver(deviceZone: info.identifier),
    zoneName: info.identifier,
  );
}
