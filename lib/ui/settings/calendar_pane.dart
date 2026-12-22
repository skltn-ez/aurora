/// Settings > Calendar: connect/disconnect accounts, the sync pickers that
/// appear once something is connected, and Sync now.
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CalendarsPort port = ref.watch(calendarsPortProvider);
    final List<String> connected =
        ref.watch(calendarConnectedProvider).value ?? const <String>[];
    final DateTime? lastSync = ref.watch(calendarLastSyncProvider).value;
    final AppClock clock = ref.watch(appClockProvider);
    final bool wayBoth =
        v.stringOf(SettingKeys.calendarSyncWay, fallback: 'both') == 'both';
    final bool inStep =
        connected.length > 1 &&
        wayBoth &&
        v.boolOf(SettingKeys.calendarSyncBetween);
    final String homeSetting = v.stringOf(
      SettingKeys.calendarHome,
      fallback: '',
    );
    final String home = connected.contains(homeSetting)
        ? homeSetting
        : (connected.isEmpty ? '' : connected.first);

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
                  way: v.stringOf(
                    SettingKeys.calendarSyncWay,
                    fallback: 'both',
                  ),
                  onWayChanged: (String way) =>
                      v.setString(SettingKeys.calendarSyncWay, way),
                ),
              ),
      if (connected.isNotEmpty) ...<Widget>[
        SettingsPickRow<String>(
          label: 'Sync',
          options: const <AuroraSegmentedOption<String>>[
            AuroraSegmentedOption<String>(value: 'both', label: 'Both ways'),
            AuroraSegmentedOption<String>(
              value: 'read',
              label: 'Only show my events',
            ),
          ],
          selected: v.stringOf(SettingKeys.calendarSyncWay, fallback: 'both'),
          onSelected: (String way) =>
              v.setString(SettingKeys.calendarSyncWay, way),
        ),
        if (connected.length > 1 && wayBoth)
          SettingsSwitchRow(
            label: 'Sync between calendars',
            sub:
                'Copy events so ${listedPublic(port.providers, connected)} match',
            value: v.boolOf(SettingKeys.calendarSyncBetween),
            onChanged: (bool x) =>
                v.setBool(SettingKeys.calendarSyncBetween, x),
          ),
        if (connected.length > 1 && wayBoth && !inStep)
          SettingsPickRow<String>(
            label: 'Put my tasks in',
            options: <AuroraSegmentedOption<String>>[
              for (final String id in connected)
                AuroraSegmentedOption<String>(
                  value: id,
                  label: port.providers.firstWhere((p) => p.id == id).name,
                ),
            ],
            selected: home,
            onSelected: (String id) =>
                v.setString(SettingKeys.calendarHome, id),
          ),
        SettingsSwitchRow(
          label: "Show what's next on Today",
          value: v.boolOf(SettingKeys.showWhatsNext),
          onChanged: (bool x) => v.setBool(SettingKeys.showWhatsNext, x),
        ),
        SettingsActionRow(
          label: 'Last synced',
          sub: lastSync == null ? 'Never' : agoLabel(lastSync, clock.now()),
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

    final String wayNote = wayBoth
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
          ? '${p.name} disconnected'
          : port.isAvailable
          ? "Couldn't disconnect ${p.name}. Try again."
          : "Calendar connections aren't available yet.",
    );
  }
}
