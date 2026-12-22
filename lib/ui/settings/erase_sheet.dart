/// The delete-everything confirmation: two steps, the second requiring the
/// word DELETE typed out, then [DataPort.deleteEverything]. There is no
/// undo — the change log goes with the data.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'settings_services.dart';
import 'settings_undo.dart';

/// Opens the erase sheet.
Future<void> showEraseSheet(BuildContext context, {required DataPort port}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Delete everything',
    builder: (BuildContext sheetContext) => _EraseSheet(port: port),
  );
}

class _EraseSheet extends ConsumerStatefulWidget {
  const _EraseSheet({required this.port});

  final DataPort port;

  @override
  ConsumerState<_EraseSheet> createState() => _EraseSheetState();
}

class _EraseSheetState extends ConsumerState<_EraseSheet> {
  final TextEditingController _confirm = TextEditingController();
  bool _armed = false;
  bool _busy = false;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  bool get _canDelete =>
      _armed && _confirm.text.trim().toUpperCase() == 'DELETE';

  Future<void> _delete() async {
    if (_busy || !_canDelete) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool ok = await widget.port.deleteEverything();
    if (!mounted) return;
    Navigator.of(context).pop();
    showSettingsToast(
      messenger,
      ok ? 'Everything deleted' : "Deleting isn't available yet.",
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Delete everything?',
          style: theme.text.title24.copyWith(color: c.ink),
        ),
        const SizedBox(height: 6),
        Text(
          'Your tasks, habits, meals, money, memories, chat history and '
          'keys will be removed, your settings go back to defaults, and '
          'calendars are disconnected. Events stay in your calendars.',
          style: theme.text.body15.copyWith(color: c.mute),
        ),
        if (_armed) ...<Widget>[
          const SizedBox(height: 16),
          Text(
            'Type DELETE to confirm',
            style: theme.text.body15.copyWith(
              color: c.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          AuroraTextField(
            controller: _confirm,
            hintText: 'DELETE',
            semanticLabel: 'Type DELETE to confirm',
            onChanged: (_) => setState(() {}),
            style: theme.text.input17Semi,
          ),
        ],
        const SizedBox(height: 16),
        AuroraPillButton(
          label: _busy ? 'Deleting…' : 'Delete everything',
          kind: AuroraPillButtonKind.danger,
          expanded: true,
          minHeight: 56,
          onPressed: _busy || (_armed && !_canDelete) ? null : _go,
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: AuroraPillButton(
            label: 'Keep it',
            kind: AuroraPillButtonKind.soft,
            minHeight: 56,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }

  void _go() {
    if (!_armed) {
      setState(() => _armed = true);
      return;
    }
    _delete();
  }
}
