/// A small sheet to type a category's monthly limit, for amounts the
/// stepper's Rs 500 steps cannot reach.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'money_format.dart';
import 'money_sheet_parts.dart';

/// Asks for a monthly limit. Returns it in minor units, or null when the
/// sheet was closed without saving. Nothing is stored here.
Future<int?> showLimitSheet(
  BuildContext context, {
  required String name,
  required int currentMinor,
  required String currency,
}) {
  return showAuroraBottomSheet<int?>(
    context: context,
    semanticLabel: 'Monthly limit',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) =>
        _LimitSheet(name: name, currentMinor: currentMinor, currency: currency),
  );
}

class _LimitSheet extends StatefulWidget {
  const _LimitSheet({
    required this.name,
    required this.currentMinor,
    required this.currency,
  });

  final String name;
  final int currentMinor;
  final String currency;

  @override
  State<_LimitSheet> createState() => _LimitSheetState();
}

class _LimitSheetState extends State<_LimitSheet> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.currentMinor > 0 ? majorAmountText(widget.currentMinor) : '',
  );
  String? _error;

  @override
  void initState() {
    super.initState();
    // Selected, so typing replaces the old amount.
    _amount.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _amount.text.length,
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    switch (parseAmount(_amount.text)) {
      case AmountOk(:final int minor):
        Navigator.of(context).pop(minor);
      case AmountError(:final String message):
        setState(() => _error = message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AmountResult typed = parseAmount(_amount.text);
    return AuroraSheetBody(
      header: MoneySheetHeader(
        title: widget.name.isEmpty ? 'Monthly limit' : '${widget.name} limit',
        onClose: () => Navigator.of(context).pop(),
      ),
      footer: AuroraPillButton(
        label: typed is AmountOk
            ? 'Set ${formatMinor(typed.minor, currency: widget.currency)}'
            : 'Set limit',
        expanded: true,
        minHeight: 56,
        onPressed: _save,
      ),
      child: AuroraTextField(
        controller: _amount,
        autofocus: true,
        hintText: 'Amount for a month',
        semanticLabel: 'Monthly limit',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() => _error = null),
        onSubmitted: (_) => _save(),
        style: theme.text.input17,
        borderRadius: 20,
        minHeight: 54,
        errorText: _error,
      ),
    );
  }
}
