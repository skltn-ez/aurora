/// Settings > Calendar: connect/disconnect accounts, the calendars each
/// connected account has (with a switch each), where new events go, and Sync
/// now. Everything shown comes from [calendarPaneProvider], which only says
/// "connected" when the phone agrees.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'connect_sheet.dart';
import 'settings_format.dart';
import 'settings_panes_a.dart';
import 'settings_providers.dart';
import 'settings_rows.dart';
import 'settings_services.dart';
import 'settings_undo.dart';
import 'settings_values.dart';

/// Settings > Calendar.
class CalendarPane extends ConsumerWidget {
  const CalendarPane({super.key, required this.v});

  final SettingsValues v;

  /// "Google Calendar and Outlook" style list of connected provider names.
  static String listedPublic(List<CalendarProviderInfo> all, List<String> ids) {
    final List<String> names = <String>[
      for (final String id in ids)
        for (final CalendarProviderInfo p in all)
          if (p.id == id) p.name,
    ];
    if (names.length <= 2) return names.join(' and ');
    return '${names.sublist(0, names.length - 1).join(', ')} '
        'and ${names.last}';
  }

  /// "9:20 am" for a time today, otherwise the usual "yesterday, 9:00 pm".
  static String lastGoodText(DateTime t, DateTime now) {
    final DateTime local = t.toLocal();
    final DateTime n = now.toLocal();
    final bool today =
        local.year == n.year && local.month == n.month && local.day == n.day;
    if (today) {
      return settingsClock(local.hour * 60 + local.minute);
    }
    return agoLabel(t, now);
  }

  /// The "Last synced" sub line: a failed sync says so, with the last good one.
  static String syncSub(CalendarPaneState s, DateTime now) {
    if (s.syncFailed) {
      final DateTime? good = s.lastGoodSync;
      return good == null
          ? "Sync failed. No sync has worked yet."
          : 'Sync failed. Last good sync ${lastGoodText(good, now)}.';
    }
    return s.lastGoodSync == null ? 'Never' : agoLabel(s.lastGoodSync, now);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CalendarsPort port = ref.watch(calendarsPortProvider);
    final CalendarPaneState s =
        ref.watch(calendarPaneProvider).value ?? CalendarPaneState.empty;
    final AppClock clock = ref.watch(appClockProvider);
    final bool wayBoth = s.way == 'both';
    // While writing is off, the writing choices are hidden. The saved settings
    // are left as they are.
    final bool writesOn = ref.watch(calendarWritesEnabledProvider);
    final List<String> connected = s.connected;
    final List<CalendarChoice> writable = <CalendarChoice>[
      for (final CalendarChoice c in s.calendars)
        if (c.writable && s.selected.contains(c.id)) c,
    ];

    final List<Widget> rows = <Widget>[
      for (final CalendarProviderInfo p in port.providers)
        connected.contains(p.id)
            ? SettingsActionRow(
                label: p.name,
                sub: 'Connected',
                cta: 'Disconnect',
                onTap: () => _disconnect(context, ref, p),
              )
            : SettingsActionRow(
                label: p.name,
                sub: 'Not connected',
                cta: 'Connect',
                onTap: () => showConnectCalendarSheet(
                  context,
                  provider: p,
                  port: port,
                  way: s.way,
                ),
              ),
      if (connected.isNotEmpty) ...<Widget>[
        for (final CalendarChoice c in s.calendars)
          SettingsSwitchRow(
            label: c.name,
            sub: c.visible ? c.account : '${c.account} · hidden on the phone',
            value: s.selected.contains(c.id),
            onChanged: (bool on) => port.setCalendarOn(c.id, on),
          ),
        if (writesOn)
          SettingsPickRow<String>(
            label: 'Sync',
            options: const <AuroraSegmentedOption<String>>[
              AuroraSegmentedOption<String>(value: 'both', label: 'Both ways'),
              AuroraSegmentedOption<String>(
                value: 'read',
                label: 'Only show my events',
              ),
            ],
            selected: s.way,
            onSelected: (String way) => port.setWay(way),
          ),
        if (writesOn && connected.length > 1 && wayBoth)
          SettingsSwitchRow(
            label: 'Sync between calendars',
            sub:
                'Copy events so ${listedPublic(port.providers, connected)} match',
            value: v.boolOf(SettingKeys.calendarSyncBetween),
            onChanged: (bool x) =>
                v.setBool(SettingKeys.calendarSyncBetween, x),
          ),
        if (writesOn && wayBoth && writable.isNotEmpty)
          SettingsPickRow<String>(
            label: 'New events go to',
            options: <AuroraSegmentedOption<String>>[
              for (final CalendarChoice c in writable)
                AuroraSegmentedOption<String>(value: c.id, label: c.name),
            ],
            selected: s.home ?? '',
            onSelected: (String id) => port.setHome(id),
          ),
        SettingsSwitchRow(
          label: "Show what's next on Today",
          value: v.boolOf(SettingKeys.showWhatsNext),
          onChanged: (bool x) => v.setBool(SettingKeys.showWhatsNext, x),
        ),
        SettingsActionRow(
          label: 'Last synced',
          sub: syncSub(s, clock.now()),
          cta: 'Sync now',
          onTap: () async {
            final bool ok = await port.syncNow();
            if (!context.mounted) return;
            final ScaffoldMessengerState messenger = ScaffoldMessenger.of(
              context,
            );
            showSettingsToast(
              messenger,
              ok ? 'Synced just now' : "Couldn't sync. Try again in a moment.",
            );
          },
        ),
      ],
    ];

    final String wayNote = !writesOn
        ? calendarReadOnlyNote
        : wayBoth
        ? 'Tasks with a time go to your calendar, and changes on either '
              'side show up on the other.'
        : 'I show your events here and never change your calendar.';
    return settingsPaneBody(
      rows,
      connected.isEmpty
          ? 'Connect one to see your events next to your tasks.'
          : wayNote,
    );
  }

  Future<void> _disconnect(
    BuildContext context,
    WidgetRef ref,
    CalendarProviderInfo p,
  ) async {
    final CalendarsPort port = ref.read(calendarsPortProvider);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool ok = await port.disconnect(p.id);
    showSettingsToast(
      messenger,
      ok
          ? '${p.name} disconnected. Events stay in your calendars.'
          : port.isAvailable
          ? "Couldn't disconnect ${p.name}. Try again."
          : "Calendar connections aren't available yet.",
    );
  }
}
