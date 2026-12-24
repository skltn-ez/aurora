/// The result sheet for a scanned product: how much was eaten, the nutrition
/// for that amount, the meal kind, and Add. Missing values stay "not listed"
/// and are saved as zero with a note.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app_providers.dart';
import '../../../data/data.dart';
import '../../../platform/barcode/barcode.dart';
import '../../money/money_undo.dart';
import '../../shared/shared.dart';
import '../food_format.dart';
import 'barcode_amount.dart';
import 'barcode_providers.dart';
import 'barcode_type_sheet.dart';

/// Shows the result sheet. Returns true when the meal was added. [onAdded]
/// runs after the save, so the page can close.
Future<bool> showBarcodeResultSheet(
  BuildContext context, {
  required FoodProduct product,
  required VoidCallback onAdded,
}) async {
  final bool? added = await showAuroraBottomSheet<bool>(
    context: context,
    semanticLabel: 'Food from barcode',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) => BarcodeResultSheet(
      product: product,
      onAdded: onAdded,
      sheetContext: sheetContext,
    ),
  );
  return added ?? false;
}

class BarcodeResultSheet extends ConsumerStatefulWidget {
  const BarcodeResultSheet({
    super.key,
    required this.product,
    required this.onAdded,
    required this.sheetContext,
  });

  final FoodProduct product;
  final VoidCallback onAdded;
  final BuildContext sheetContext;

  @override
  ConsumerState<BarcodeResultSheet> createState() => _BarcodeResultSheetState();
}

class _BarcodeResultSheetState extends ConsumerState<BarcodeResultSheet> {
  static const List<String> _kinds = <String>[
    'Breakfast',
    'Lunch',
    'Dinner',
    'Snack',
  ];

  late FoodProduct _product;
  late BarcodeAmounts _amounts;
  late String _kind;
  final TextEditingController _own = TextEditingController();
  final TextEditingController _kcal = TextEditingController();
  int _choiceIndex = 0;
  bool _choosingOwn = false;
  bool _saving = false;
  bool _added = false;
  String? _kcalError;

  @override
  void initState() {
    super.initState();
    _product = widget.product;
    _amounts = amountsFor(_product);
    _kind = _kindFor(ref.read(appClockProvider).now());
  }

  @override
  void dispose() {
    _own.dispose();
    _kcal.dispose();
    super.dispose();
  }

  /// The meal for the time of day, as the photo flow picks it.
  static String _kindFor(DateTime now) {
    final int minutes = now.hour * 60 + now.minute;
    if (minutes >= 4 * 60 && minutes < 11 * 60) return 'Breakfast';
    if (minutes >= 11 * 60 && minutes < 16 * 60) return 'Lunch';
    if (minutes >= 16 * 60 && minutes < 21 * 60) return 'Dinner';
    return 'Snack';
  }

  double? get _ownValue {
    final String text = _own.text.trim().replaceAll(',', '.');
    if (text.isEmpty) return null;
    final double? value = double.tryParse(text);
    if (value == null || !value.isFinite || value <= 0) return null;
    return value;
  }

  BarcodeChoice? get _selectedChoice =>
      _choiceIndex >= 0 && _choiceIndex < _amounts.choices.length
      ? _amounts.choices[_choiceIndex]
      : null;

  Nutriments get _nutrition {
    if (_choosingOwn) {
      final double? own = _ownValue;
      if (own == null) return Nutriments.empty;
      final BarcodeChoice ownChoice = BarcodeChoice(
        kind: BarcodeChoiceKind.own,
        label: '',
        itemText: '',
      );
      return _amounts.nutrientsOf(_product, ownChoice, own: own);
    }
    final BarcodeChoice? choice = _selectedChoice;
    if (choice == null) return Nutriments.empty;
    return _amounts.nutrientsOf(_product, choice);
  }

  String get _amountText {
    if (_choosingOwn) {
      final double? own = _ownValue;
      return own == null ? 'your amount' : _amounts.ownItemText(own);
    }
    return _selectedChoice?.itemText ?? '';
  }

  double? get _typedKcal {
    final String text = _kcal.text.trim().replaceAll(',', '.');
    if (text.isEmpty) return null;
    final double? value = double.tryParse(text);
    if (value == null || !value.isFinite || value < 0) return null;
    return value;
  }

  double? get _kcalForMeal => _nutrition.kcal ?? _typedKcal;

  bool get _canAdd {
    if (_saving || _added) return false;
    if (_choosingOwn && _ownValue == null) return false;
    final double? kcal = _kcalForMeal;
    return kcal != null && kcal >= 0 && kcal <= 5000;
  }

  void _pickChoice(int index) {
    setState(() {
      _choiceIndex = index;
      _choosingOwn = false;
    });
  }

  void _ownChanged(String text) {
    setState(() {
      _choosingOwn = text.trim().isNotEmpty;
      _kcalError = null;
    });
  }

  Future<void> _changeValues() async {
    final FoodProduct? changed = await showBarcodeTypeSheet(
      context,
      code: _product.code,
      initial: _product,
      save: (FoodProduct product) =>
          ref.read(knownFoodProductsProvider).save(product),
    );
    if (changed == null || !mounted) return;
    setState(() {
      _product = changed;
      _amounts = amountsFor(changed);
      _choiceIndex = 0;
      _choosingOwn = false;
      _own.clear();
    });
  }

  Future<void> _add() async {
    if (!_canAdd) return;
    final double? typedKcal = _typedKcal;
    if (_nutrition.kcal == null && (typedKcal == null || typedKcal > 5000)) {
      setState(() => _kcalError = 'Type the calories, from 0 to 5000.');
      return;
    }
    setState(() {
      _saving = true;
      _kcalError = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final FoodRepository repo = ref.read(foodRepositoryProvider);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final String day = ref.read(appClockProvider).today();
    final Nutriments nutrition = _nutrition;
    final double kcal = _kcalForMeal!;
    final String itemName = '${_product.name}, $_amountText';
    final String note = missingNutritionNote(nutrition);
    final String kind = _kind;
    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () => repo.createMeal(
        day: day,
        mealType: kind,
        note: note,
        source: 'user',
        items: <MealItemDraft>[
          MealItemDraft(
            name: itemName,
            kcal: kcal.round(),
            proteinG: _oneDecimal(nutrition.proteinG ?? 0),
            carbsG: _oneDecimal(nutrition.carbsG ?? 0),
            fatG: _oneDecimal(nutrition.fatG ?? 0),
            servings: 1,
          ),
        ],
      ),
      message: '${_product.name} added to ${kind.toLowerCase()}',
    );
    if (!mounted) return;
    if (action == null) {
      setState(() => _saving = false);
      return;
    }
    setState(() {
      _saving = false;
      _added = true;
    });
    Navigator.of(context).pop(true);
    widget.onAdded();
  }

  static double _oneDecimal(double value) => (value * 10).round() / 10;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String subtitle = <String>[
      if (_product.brand.isNotEmpty) _product.brand,
      if (_product.packSize.isNotEmpty) _product.packSize,
    ].join(', ');
    final Nutriments nutrition = _nutrition;

    return AuroraSheetBody(
      header: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _product.name,
                  style: theme.text.title24.copyWith(color: c.ink),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      subtitle,
                      style: theme.text.body15.copyWith(color: c.mute),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          AuroraIconButton(
            icon: const Icon(Icons.close, size: 18),
            semanticLabel: 'Close',
            onPressed: _saving
                ? null
                : () => Navigator.of(widget.sheetContext).maybePop(),
          ),
        ],
      ),
      footer: AuroraPillButton(
        label: _added
            ? 'Added'
            : _saving
            ? 'Adding…'
            : 'Add',
        expanded: true,
        minHeight: 58,
        onPressed: _canAdd ? _add : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            'How much did you eat?',
            style: theme.text.body16.copyWith(color: c.ink),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (int i = 0; i < _amounts.choices.length; i++)
                AuroraChip(
                  label: _amounts.choices[i].label,
                  selected: !_choosingOwn && _choiceIndex == i,
                  onPressed: _saving ? null : () => _pickChoice(i),
                ),
              AuroraChip(
                label: 'Your own amount',
                selected: _choosingOwn,
                onPressed: _saving
                    ? null
                    : () => setState(() => _choosingOwn = true),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AuroraTextField(
            controller: _own,
            label: _amounts.ownFieldLabel,
            hintText: _amounts.gramsBased
                ? 'For example 75'
                : 'For example 1.5',
            semanticLabel: _amounts.ownFieldLabel,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            enabled: !_saving,
            onChanged: _ownChanged,
          ),
          const SizedBox(height: 18),
          Text(
            'For $_amountText',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
          const SizedBox(height: 6),
          _NutritionRow(
            label: 'Calories',
            value: _kcalText(nutrition.kcal ?? _typedKcal),
          ),
          _NutritionRow(
            label: 'Protein',
            value: _gramsText(nutrition.proteinG),
          ),
          _NutritionRow(label: 'Carbs', value: _gramsText(nutrition.carbsG)),
          _NutritionRow(label: 'Fat', value: _gramsText(nutrition.fatG)),
          if (nutrition.kcal == null &&
              !(_choosingOwn && _ownValue == null)) ...<Widget>[
            const SizedBox(height: 10),
            AuroraTextField(
              controller: _kcal,
              label: 'Calories',
              hintText: 'Type the calories',
              semanticLabel: 'Calories for this amount',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              enabled: !_saving,
              errorText: _kcalError,
              onChanged: (_) => setState(() => _kcalError = null),
            ),
          ],
          const SizedBox(height: 18),
          Text('Counted as', style: theme.text.body15.copyWith(color: c.mute)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String kind in _kinds)
                AuroraChip(
                  label: kind,
                  selected: _kind == kind,
                  semanticLabel: 'Counted as $kind',
                  onPressed: _saving
                      ? null
                      : () => setState(() => _kind = kind),
                ),
            ],
          ),
          if (_product.userTyped) ...<Widget>[
            const SizedBox(height: 12),
            AuroraPillButton(
              label: 'Change values',
              kind: AuroraPillButtonKind.soft,
              minHeight: 48,
              onPressed: _saving ? null : _changeValues,
            ),
          ],
          const SizedBox(height: 18),
          if (_product.userTyped)
            Text(
              'The values you typed in, kept on this phone.',
              style: theme.text.body14.copyWith(color: c.mute),
            )
          else ...<Widget>[
            Text(
              'From Open Food Facts, made by volunteers. Check the pack.',
              style: theme.text.body14.copyWith(color: c.mute),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: <Widget>[
                _ExternalLink(
                  label: 'Open Food Facts',
                  url:
                      'https://world.openfoodfacts.org/product/${_product.code}',
                ),
                const _ExternalLink(
                  label: 'Open Database License',
                  url: 'https://opendatacommons.org/licenses/odbl/1-0/',
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _kcalText(double? value) =>
      value == null ? 'not listed' : '${formatKcal(value)} kcal';

  static String _gramsText(double? value) =>
      value == null ? 'not listed' : '${formatKcal(value)} g';
}

class _NutritionRow extends StatelessWidget {
  const _NutritionRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(label, style: theme.text.body16.copyWith(color: c.ink)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.text.body16.copyWith(
                color: value == 'not listed' ? c.mute2 : c.ink,
                fontWeight: value == 'not listed'
                    ? FontWeight.w400
                    : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExternalLink extends StatelessWidget {
  const _ExternalLink({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return AuroraPressable(
      semanticLabel: '$label, opens a web page',
      onTap: () => unawaited(
        launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
          widthFactor: 1,
          child: Text(
            label,
            style: theme.text.link.copyWith(color: theme.colors.link),
          ),
        ),
      ),
    );
  }
}
