/// The small sheets around a scan: unknown product, a lookup problem, and
/// typing the digits printed under the barcode.
library;

import 'package:material_ui/material_ui.dart';

import '../../../platform/barcode/barcode.dart';
import '../../shared/shared.dart';

enum BarcodeNotFoundAction { typeItIn, scanAgain }

enum BarcodeProblemAction { tryAgain, typeItIn, typeTheNumber }

Widget _header(
  BuildContext context,
  String title,
  String? subtitle,
  VoidCallback onClose,
) {
  final AuroraTheme theme = AuroraTheme.of(context);
  final AuroraColors c = theme.colors;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: theme.text.title24.copyWith(color: c.ink)),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  subtitle,
                  style: theme.text.body15.copyWith(color: c.mute),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(width: 12),
      AuroraIconButton(
        icon: const Icon(Icons.close, size: 18),
        semanticLabel: 'Close',
        onPressed: onClose,
      ),
    ],
  );
}

/// "I don't know this one yet." with typing and rescanning.
Future<BarcodeNotFoundAction?> showBarcodeNotFoundSheet(BuildContext context) {
  return showAuroraBottomSheet<BarcodeNotFoundAction>(
    context: context,
    semanticLabel: "I don't know this one yet",
    builder: (BuildContext sheetContext) {
      return AuroraSheetBody(
        header: _header(
          sheetContext,
          "I don't know this one yet.",
          'Scan again, or type the values from the pack.',
          () => Navigator.of(sheetContext).maybePop(),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AuroraPillButton(
              label: 'Type it in',
              expanded: true,
              minHeight: 54,
              onPressed: () =>
                  Navigator.of(sheetContext)
                      .pop(BarcodeNotFoundAction.typeItIn),
            ),
            const SizedBox(height: 8),
            AuroraPillButton(
              label: 'Scan again',
              kind: AuroraPillButtonKind.soft,
              expanded: true,
              minHeight: 54,
              onPressed: () =>
                  Navigator.of(sheetContext)
                      .pop(BarcodeNotFoundAction.scanAgain),
            ),
          ],
        ),
      );
    },
  );
}

/// Busy, offline or otherwise failed. Shows [message] and the ways on.
Future<BarcodeProblemAction?> showBarcodeProblemSheet(
  BuildContext context, {
  required String message,
}) {
  return showAuroraBottomSheet<BarcodeProblemAction>(
    context: context,
    semanticLabel: 'Barcode lookup problem',
    builder: (BuildContext sheetContext) {
      final AuroraTheme theme = AuroraTheme.of(sheetContext);
      return AuroraSheetBody(
        header: _header(
          sheetContext,
          'Could not look it up',
          null,
          () => Navigator.of(sheetContext).maybePop(),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              message,
              style: theme.text.body16.copyWith(color: theme.colors.ink),
            ),
            const SizedBox(height: 16),
            AuroraPillButton(
              label: 'Try again',
              expanded: true,
              minHeight: 54,
              onPressed: () =>
                  Navigator.of(sheetContext).pop(BarcodeProblemAction.tryAgain),
            ),
            const SizedBox(height: 8),
            AuroraPillButton(
              label: 'Type it in',
              kind: AuroraPillButtonKind.soft,
              expanded: true,
              minHeight: 54,
              onPressed: () =>
                  Navigator.of(sheetContext).pop(BarcodeProblemAction.typeItIn),
            ),
            const SizedBox(height: 8),
            AuroraPillButton(
              label: 'Type the number',
              kind: AuroraPillButtonKind.soft,
              expanded: true,
              minHeight: 54,
              onPressed: () =>
                  Navigator.of(sheetContext)
                      .pop(BarcodeProblemAction.typeTheNumber),
            ),
          ],
        ),
      );
    },
  );
}

/// Asks for the digits under the barcode. Returns a validated number.
Future<String?> showBarcodeNumberSheet(BuildContext context) {
  return showAuroraBottomSheet<String>(
    context: context,
    semanticLabel: 'Type the number',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) =>
        _BarcodeNumberSheet(sheetContext: sheetContext),
  );
}

final class _BarcodeNumberSheet extends StatefulWidget {
  const _BarcodeNumberSheet({required this.sheetContext});

  final BuildContext sheetContext;

  @override
  State<_BarcodeNumberSheet> createState() => _BarcodeNumberSheetState();
}

class _BarcodeNumberSheetState extends State<_BarcodeNumberSheet> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _find() {
    final String? code = validateBarcodeDigits(_controller.text);
    if (code == null) {
      setState(() {
        _error = _controller.text.trim().isEmpty
            ? 'Type the number under the barcode.'
            : "That number doesn't look right. Check the digits.";
      });
      return;
    }
    Navigator.of(widget.sheetContext).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    return AuroraSheetBody(
      header: _header(
        context,
        'Type the number',
        'The number is printed under the barcode.',
        () => Navigator.of(widget.sheetContext).maybePop(),
      ),
      footer: AuroraPillButton(
        label: 'Find food',
        expanded: true,
        minHeight: 56,
        onPressed: _find,
      ),
      child: AuroraTextField(
        controller: _controller,
        hintText: 'Digits only',
        semanticLabel: 'Barcode number',
        keyboardType: TextInputType.number,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _find(),
        errorText: _error,
      ),
    );
  }
}
