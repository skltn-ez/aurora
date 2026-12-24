/// "I can't read photos here": what an online browser shows when a photo or
/// receipt would need the phone's AI key.
library;

import 'package:material_ui/material_ui.dart';

import '../ui/shared/shared.dart';
import 'web_buttons.dart';

/// Which screen asked.
enum OnlineBlindFrom { food, money }

Future<void> showOnlineBlindSheet(
  BuildContext context, {
  required OnlineBlindFrom from,
  required VoidCallback onOther,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: "I can't read photos here",
    builder: (BuildContext sheetContext) =>
        _OnlineBlindSheet(from: from, onOther: onOther),
  );
}

String _subtitleFor(OnlineBlindFrom from) => switch (from) {
  OnlineBlindFrom.money =>
    'Your AI reads photos, and its key stays on your phone. Scan the receipt '
        'there, or type it in here.',
  OnlineBlindFrom.food =>
    "Your AI reads photos, and its key stays on your phone. Take the photo "
        'there, or tell me what you ate.',
};

String _otherLabelFor(OnlineBlindFrom from) => switch (from) {
  OnlineBlindFrom.money => 'Type it in',
  OnlineBlindFrom.food => 'Say what you ate',
};

class _OnlineBlindSheet extends StatefulWidget {
  const _OnlineBlindSheet({required this.from, required this.onOther});

  final OnlineBlindFrom from;
  final VoidCallback onOther;

  @override
  State<_OnlineBlindSheet> createState() => _OnlineBlindSheetState();
}

class _OnlineBlindSheetState extends State<_OnlineBlindSheet> {
  bool _closed = false;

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
                    "I can't read photos here",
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
        WebPillButton(
          label: _otherLabelFor(widget.from),
          onPressed: () => _closeThen(widget.onOther),
          minHeight: 56,
          fontSize: 17,
        ),
        const SizedBox(height: 10),
        WebPillButton(
          label: 'Not now',
          onPressed: _close,
          primary: false,
          minHeight: 48,
          fontSize: 16,
        ),
      ],
    );
  }
}
