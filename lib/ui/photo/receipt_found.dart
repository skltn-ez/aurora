/// The checked receipt inside the receipt sheet: the day, the amount field
/// (editable), the category chips and the add button.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';

/// A typed amount as plain major units for the field.
String majorText(int minor) {
  final int major = minor ~/ 100;
  final int rest = minor.abs() % 100;
  return rest == 0 ? '$major' : '$major.${rest.toString().padLeft(2, '0')}';
}

class ReceiptFoundBody extends StatelessWidget {
  const ReceiptFoundBody({
    super.key,
    required this.dayLabel,
    required this.amount,
    required this.currency,
    required this.categories,
    required this.categoryId,
    required this.cta,
    required this.adding,
    required this.onAmountChanged,
    required this.onCategory,
    required this.onAdd,
    this.errorText,
  });

  final String dayLabel;
  final TextEditingController amount;
  final String currency;

  /// Expense categories, in the order the money repository gives them.
  final List<Category> categories;

  /// The category to show as chosen.
  final String? categoryId;
  final String cta;
  final bool adding;
  final String? errorText;
  final VoidCallback onAmountChanged;
  final ValueChanged<String> onCategory;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(dayLabel, style: theme.text.body15.copyWith(color: c.mute)),
          const SizedBox(height: 12),
          AuroraTextField(
            controller: amount,
            hintText: '0',
            semanticLabel: 'Amount',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => onAmountChanged(),
            style: theme.text.amount34,
            prefix: Text(
              currency,
              style: theme.text.amount34.copyWith(color: c.mute),
            ),
            borderRadius: 22,
            minHeight: 72,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            errorText: errorText,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final Category cat in categories)
                AuroraChip(
                  label: cat.name,
                  selected: cat.id == categoryId,
                  onPressed: adding ? null : () => onCategory(cat.id),
                ),
            ],
          ),
          const SizedBox(height: 16),
          AuroraPillButton(
            label: cta,
            expanded: true,
            minHeight: 56,
            onPressed: adding ? null : onAdd,
          ),
        ],
      ),
    );
  }
}
