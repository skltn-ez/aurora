/// The ConnectCalendar sheet. Steps: allow calendar access, then pick the
/// calendars of the account (switches) and where new events go, then connect.
/// Nothing is saved until Connect, so the home calendar is visible before the
/// first write.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../shared/shared.dart';
import 'settings_rows.dart';
import 'settings_services.dart';
import 'settings_undo.dart';

/// The wayNote text, same as the Calendar pane's note.
String calendarWayNote(bool both) => both
    ? 'Tasks with a time go to your calendar, and changes on either side '
          'show up on the other.'
    : 'I show your events here and never change your calendar.';

/// What the sheet says when the phone has no account for [providerId].
String missingAccountText(String providerId) => switch (providerId) {
  'google' => "Add your Google account in the phone's settings first.",
  'outlook' =>
    "Add your Outlook or Exchange account in the phone's settings first.",
  _ => "Add a calendar account in the phone's settings first.",
};

/// Opens the connect sheet for [provider]. [way] is the current
/// `calendarSyncWay`, the sheet's starting choice.
Future<void> showConnectCalendarSheet(
  BuildContext context, {
  required CalendarProviderInfo provider,
  required CalendarsPort port,
  required String way,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Connect ${provider.name}',
    builder: (BuildContext sheetContext) =>
        _ConnectSheet(provider: provider, port: port, way: way),
  );
}

enum _Step { access, refused, noAccount, pick }

class _ConnectSheet extends ConsumerStatefulWidget {
  const _ConnectSheet({
    required this.provider,
    required this.port,
    required this.way,
  });

  final CalendarProviderInfo provider;
  final CalendarsPort port;
  final String way;

  @override
  ConsumerState<_ConnectSheet> createState() => _ConnectSheetState();
}

class _ConnectSheetState extends ConsumerState<_ConnectSheet> {
  _Step _step = _Step.access;
  bool _busy = false;
  String? _error;
  late String _way = widget.way;
  List<CalendarChoice> _calendars = const <CalendarChoice>[];
  Set<String> _selected = <String>{};
  String? _home;

  /// The primary writable calendar that is on, else the first such one.
  String? _pickHome() {
    final List<CalendarChoice> writable = <CalendarChoice>[
      for (final CalendarChoice c in _calendars)
        if (c.writable && _selected.contains(c.id)) c,
    ];
    for (final CalendarChoice c in writable) {
      if (c.primary) return c.id;
    }
    return writable.isEmpty ? null : writable.first.id;
  }

  /// Asks the phone for access, then lists the account's calendars.
  Future<void> _allow() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final CalendarAccessResult access = await widget.port.requestAccess();
    if (!mounted) return;
    if (access == CalendarAccessResult.refused) {
      setState(() {
        _busy = false;
        _step = _Step.refused;
      });
      return;
    }
    final List<CalendarChoice> list = await widget.port.accountsOf(
      widget.provider.id,
    );
    if (!mounted) return;
    if (list.isEmpty) {
      setState(() {
        _busy = false;
        _step = _Step.noAccount;
      });
      return;
    }
    setState(() {
      _busy = false;
      _calendars = list;
      _selected = <String>{
        for (final CalendarChoice c in list)
          if (c.visible) c.id,
      };
      _home = _pickHome();
      _step = _Step.pick;
    });
  }

  Future<void> _connect() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool ok = await widget.port.connect(
      widget.provider.id,
      way: _way,
      selected: _selected,
      home: _home,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      showSettingsToast(messenger, '${widget.provider.name} connected');
      return;
    }
    setState(() {
      _busy = false;
      _error = "Couldn't connect ${widget.provider.name}. Try again.";
    });
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool both = _way == 'both';
    final bool writesOn = ref.watch(calendarWritesEnabledProvider);
    final List<CalendarChoice> writable = <CalendarChoice>[
      for (final CalendarChoice x in _calendars)
        if (x.writable && _selected.contains(x.id)) x,
    ];
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Connect ${widget.provider.name}',
                      style: theme.text.title24.copyWith(color: c.ink),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.provider.detail,
                      style: theme.text.body15.copyWith(color: c.mute),
                    ),
                  ],
                ),
              ),
              AuroraIconButton(
                icon: Icon(Icons.close, size: 18, color: c.ink),
                semanticLabel: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                backgroundColor: c.soft,
                foregroundColor: c.ink,
                iconSize: 18,
                visualSize: 44,
              ),
            ],
          ),
          const SizedBox(height: 16),
          // While writing is off the sync choice is hidden and _way keeps the
          // saved value, so connecting does not change it.
          if (writesOn) ...<Widget>[
            Text('Sync', style: theme.text.body15.copyWith(color: c.mute)),
            const SizedBox(height: 8),
            AuroraSegmentedOptions<String>(
              options: const <AuroraSegmentedOption<String>>[
                AuroraSegmentedOption<String>(
                  value: 'both',
                  label: 'Both ways',
                ),
                AuroraSegmentedOption<String>(
                  value: 'read',
                  label: 'Only show my events',
                ),
              ],
              selected: _way,
              onSelected: (String way) {
                setState(() {
                  _way = way;
                  if (way == 'both' && _home == null) _home = _pickHome();
                });
              },
            ),
            const SizedBox(height: 12),
          ],
          Text(
            writesOn ? calendarWayNote(both) : calendarReadOnlyNote,
            style: theme.text.body15.copyWith(color: c.mute),
          ),
          if (_step == _Step.pick) ...<Widget>[
            const SizedBox(height: 16),
            Text('Calendars', style: theme.text.body15.copyWith(color: c.mute)),
            for (final CalendarChoice x in _calendars)
              SettingsSwitchRow(
                label: x.name,
                sub: x.visible
                    ? x.account
                    : '${x.account} · hidden on the phone',
                value: _selected.contains(x.id),
                onChanged: (bool on) => setState(() {
                  if (on) {
                    _selected.add(x.id);
                  } else {
                    _selected.remove(x.id);
                  }
                  if (!writable.any((CalendarChoice w) => w.id == _home)) {
                    _home = _pickHome();
                  }
                }),
              ),
            if (writesOn && both && writable.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                'New events go to',
                style: theme.text.body15.copyWith(color: c.mute),
              ),
              const SizedBox(height: 8),
              AuroraSegmentedOptions<String>(
                options: <AuroraSegmentedOption<String>>[
                  for (final CalendarChoice w in writable)
                    AuroraSegmentedOption<String>(value: w.id, label: w.name),
                ],
                selected: _home ?? '',
                onSelected: (String id) => setState(() => _home = id),
              ),
            ],
          ],
          if (_step == _Step.refused) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              "Aurora needs calendar access to show your events. Turn it on "
              "in the phone's settings.",
              style: theme.text.body15.copyWith(color: c.red),
            ),
          ],
          if (_step == _Step.noAccount) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              missingAccountText(widget.provider.id),
              style: theme.text.body15.copyWith(color: c.red),
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.text.body15.copyWith(color: c.red),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (_step == _Step.access)
            AuroraPillButton(
              label: _busy ? 'Waiting…' : 'Allow access',
              expanded: true,
              minHeight: 56,
              onPressed: _busy ? null : _allow,
            ),
          if (_step == _Step.refused)
            AuroraPillButton(
              label: 'Open settings',
              expanded: true,
              minHeight: 56,
              onPressed: () => widget.port.openSettings(),
            ),
          if (_step == _Step.pick)
            AuroraPillButton(
              label: _busy ? 'Connecting…' : 'Connect',
              expanded: true,
              minHeight: 56,
              onPressed: _busy ? null : _connect,
            ),
        ],
      ),
    );
  }
}
