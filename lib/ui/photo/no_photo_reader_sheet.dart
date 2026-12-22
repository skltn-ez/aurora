/// "I can't read photos yet": the sheet a photo or receipt screen shows when
/// no saved key can read a picture. It offers a key, or the way that screen
/// takes the same thing without a photo.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';

/// Which screen asked: food offers "Say what you ate", money offers
/// "Type it in". The words come from the design.
enum NoPhotoReaderFrom { food, money }

/// Opens the sheet. [onAddKey] and [onOther] run once, after the sheet has
/// closed.
Future<void> showNoPhotoReaderSheet(
  BuildContext context, {
  required NoPhotoReaderFrom from,
  required VoidCallback onAddKey,
  required VoidCallback onOther,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: _title,
    builder: (BuildContext sheetContext) =>
        _NoPhotoReaderSheet(from: from, onAddKey: onAddKey, onOther: onOther),
  );
}

const String _title = "I can't read photos yet";

String _subtitleFor(NoPhotoReaderFrom from) => switch (from) {
  NoPhotoReaderFrom.money =>
    'Reading a receipt needs an AI service. Add a key for one, or type the '
        'expense in.',
  NoPhotoReaderFrom.food =>
    "Reading a photo needs an AI service. Add a key for one, or tell me what "
        "you ate and I'll count what I know.",
};

String _sideLabelFor(NoPhotoReaderFrom from) => switch (from) {
  NoPhotoReaderFrom.money => 'Type it in',
  NoPhotoReaderFrom.food => 'Say what you ate',
};

class _NoPhotoReaderSheet extends StatefulWidget {
  const _NoPhotoReaderSheet({
    required this.from,
    required this.onAddKey,
    required this.onOther,
  });

  final NoPhotoReaderFrom from;
  final VoidCallback onAddKey;
  final VoidCallback onOther;

  @override
  State<_NoPhotoReaderSheet> createState() => _NoPhotoReaderSheetState();
}

class _NoPhotoReaderSheetState extends State<_NoPhotoReaderSheet> {
  /// Guards both buttons: a second, fast tap must not run a callback again.
  bool _closed = false;

  /// Closes the sheet, then runs [action] once.
  void _closeThen(VoidCallback action) {
    if (_closed) return;
    _closed = true;
    Navigator.of(context).pop();
    action();
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _title,
                    style: theme.text.title24.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _subtitleFor(widget.from),
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            AuroraIconButton(
              icon: Icon(Icons.close, size: 18, color: c.ink),
              semanticLabel: 'Close',
              onPressed: _close,
              backgroundColor: c.soft,
              foregroundColor: c.ink,
              iconSize: 18,
              visualSize: 44,
            ),
          ],
        ),
        const SizedBox(height: 16),
        AuroraPillButton(
          label: 'Add a key',
          expanded: true,
          minHeight: 56,
          onPressed: () => _closeThen(widget.onAddKey),
        ),
        const SizedBox(height: 10),
        AuroraPillButton(
          label: _sideLabelFor(widget.from),
          kind: AuroraPillButtonKind.soft,
          expanded: true,
          minHeight: 48,
          onPressed: () => _closeThen(widget.onOther),
        ),
      ],
    );
  }
}
