/// Builds the phone's side of "Use on your computer" over the shell's own
/// database, assistant service and calendars.
library;

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_calendar.dart';
import 'package:aurora/link/link_host.dart';
import 'package:aurora/link/web_bundle.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:flutter/services.dart';

/// Null when this build carries no browser version; Settings then has no
/// "Use on your computer".
Future<LinkHost?> openComputerLink({
  required AuroraDatabase db,
  required SettingsRepository settings,
  required AiAgent ai,
  required CalendarsPort calendars,
  AssetBundle? assets,
}) async {
  final AssetBundle bundle = assets ?? rootBundle;
  final String version;
  try {
    version = (await bundle.loadString(kWebVersionAsset, cache: false)).trim();
  } catch (_) {
    return null;
  }
  // Loaded when the first browser asks, not when the app starts.
  Future<WebBundle>? pages;
  return LinkHost(
    db: db,
    version: version,
    ai: ai,
    loadAsset: (String path) async {
      final Future<WebBundle> loading = pages ??= bundle
          .load(kWebBundleAsset)
          .then(WebBundle.new);
      try {
        return (await loading).read(path);
      } catch (_) {
        pages = null;
        rethrow;
      }
    },
    calendars: () async => <LinkCalendar>[
      for (final CalendarChoice c
          in (await calendars.watchPane().first).calendars)
        LinkCalendar(id: c.id, name: c.name, colour: c.color),
    ],
    idleOff: () =>
        settings.getBool(SettingKeys.computerLinkIdleOff, fallback: true),
  );
}
