/// The ConnectCalendar sheet: which way events sync, then the provider's
/// own sign-in through [CalendarsPort.connect].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'settings_services.dart';
import 'settings_undo.dart';

/// The wayNote text, same as the Calendar pane's note.
String calendarWayNote(bool both) => both
    ? 'Tasks with a time go to your calendar, and changes on either side '
          'show up on the other.'
    : 'I show your events here and never change your calendar.';

/// Opens the connect sheet for [provider]. [way] is the current
/// `calendarSyncWay` setting; [onWayChanged] writes it when the pick changes.
Future<void> showConnectCalendarSheet(
  BuildContext context, {
  required CalendarProviderInfo provider,
  required CalendarsPort port,
  required String way,
  required ValueChanged<String> onWayChanged,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Connect ${provider.name}',
    builder: (BuildContext sheetContext) => _ConnectSheet(
      provider: provider,
      port: port,
      way: way,
      onWayChanged: onWayChanged,
    ),
  );
}

class _ConnectSheet extends ConsumerStatefulWidget {
  const _ConnectSheet({
    required this.provider,
    required this.port,
    required this.way,
    required this.onWayChanged,
  });

  final CalendarProviderInfo provider;
  final CalendarsPort port;
  final String way;
  final ValueChanged<String> onWayChanged;

  @override
  ConsumerState<_ConnectSheet> createState() => _ConnectSheetState();
}

class _ConnectSheetState extends ConsumerState<_ConnectSheet> {
  bool _connecting = false;
  String? _error;
  late String _way = widget.way;

  Future<void> _connect() async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _error = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool ok = await widget.port.connect(widget.provider.id, way: _way);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      showSettingsToast(messenger, '${widget.provider.name} connected');
      return;
    }
    setState(() {
      _connecting = false;
      _error = widget.port.isAvailable
          ? "Couldn't connect ${widget.provider.name}. Try again."
          : "Calendar connections aren't available yet.";
    });
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool both = _way == 'both';
    return Column(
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
        Text('Sync', style: theme.text.body15.copyWith(color: c.mute)),
        const SizedBox(height: 8),
        AuroraSegmentedOptions<String>(
          options: const <AuroraSegmentedOption<String>>[
            AuroraSegmentedOption<String>(value: 'both', label: 'Both ways'),
            AuroraSegmentedOption<String>(
              value: 'read',
              label: 'Only show my events',
            ),
          ],
          selected: _way,
          onSelected: (String way) {
            setState(() => _way = way);
            widget.onWayChanged(way);
          },
        ),
        const SizedBox(height: 12),
        Text(
          calendarWayNote(both),
          style: theme.text.body15.copyWith(color: c.mute),
        ),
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
        AuroraPillButton(
          label: _connecting ? 'Connecting…' : widget.provider.continueLabel,
          expanded: true,
          minHeight: 56,
          onPressed: _connecting ? null : _connect,
        ),
      ],
    );
  }
}
