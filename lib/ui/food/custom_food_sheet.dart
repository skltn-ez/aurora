/// "Add food yourself": type the totals for what you had, or change the values
/// of one item already in a meal. Both go through the change history, so the
/// toast carries an Undo that reverts exactly this write.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../../platform/barcode/barcode.dart';
import '../money/money_undo.dart';
import '../shared/shared.dart';
import 'barcode/barcode_amount.dart';
import 'food_format.dart';
import 'food_providers.dart';

/// Opens the sheet. With [item] it changes that item's values; without it, it
/// adds a new food to today. Returns true when something was saved.
Future<bool> showCustomFoodSheet(BuildContext context, {MealItem? item}) async {
  final bool? saved = await showAuroraBottomSheet<bool>(
    context: context,
    semanticLabel: item == null ? 'Add food' : 'Change values',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) =>
        _CustomFoodSheet(item: item, sheetContext: sheetContext),
  );
  return saved ?? false;
}

class _CustomFoodSheet extends ConsumerStatefulWidget {
  const _CustomFoodSheet({required this.item, required this.sheetContext});

  final MealItem? item;
  final BuildContext sheetContext;

  @override
  ConsumerState<_CustomFoodSheet> createState() => _CustomFoodSheetState();
}

class _CustomFoodSheetState extends ConsumerState<_CustomFoodSheet> {
  static const List<String> _kinds = <String>[
    'Breakfast',
    'Lunch',
    'Dinner',
    'Snack',
  ];

  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _kcal;
  late final TextEditingController _protein;
  late final TextEditingController _carbs;
  late final TextEditingController _fat;
  late String _kind;
  String? _error;
  bool _saving = false;

  bool get _changing => widget.item != null;

  @override
  void initState() {
    super.initState();
    final MealItem? item = widget.item;
    _name = TextEditingController(text: item?.name ?? '');
    _amount = TextEditingController();
    _kcal = TextEditingController(text: _text(item?.kcal.toDouble()));
    _protein = TextEditingController(text: _text(item?.proteinG));
    _carbs = TextEditingController(text: _text(item?.carbsG));
    _fat = TextEditingController(text: _text(item?.fatG));
    _kind = mealKindForTime(ref.read(appClockProvider).now());
  }

  /// `38` for 38 and for 38.0; `38.3` stays exactly as saved.
  static String _text(double? value) =>
      value == null ? '' : formatProductNumber(value);

  /// The item inside [bundle], or null when the meal no longer has it.
  static MealItem? _itemIn(MealBundle? bundle, String id) {
    if (bundle == null) return null;
    for (final MealItem item in bundle.items) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _kcal.dispose();
    _protein.dispose();
    _carbs.dispose();
    _fat.dispose();
    super.dispose();
  }

  /// A typed number, or null when the field is empty or not a number. A comma
  /// counts as the decimal point, as the pack may print it that way.
  static double? _number(String raw) {
    final String text = raw.trim().replaceAll(',', '.');
    if (text.isEmpty) return null;
    return double.tryParse(text);
  }

  /// True when [raw] is empty or a finite number from 0 to [max].
  static bool _inRange(String raw, double max) {
    final double? value = _number(raw);
    if (value == null) return raw.trim().isEmpty;
    return value.isFinite && value >= 0 && value <= max;
  }

  static double _oneDecimal(double value) => (value * 10).round() / 10;

  static double? _oneDecimalOrNull(double? value) =>
      value == null ? null : _oneDecimal(value);

  String get _cleanName => _name.text.replaceAll(RegExp(r'\s+'), ' ').trim();

  Future<void> _save() async {
    if (_saving) return;
    final String name = _cleanName;
    if (name.isEmpty) {
      setState(() => _error = 'Give the food a name.');
      return;
    }
    if (!_inRange(_kcal.text, 5000) || _number(_kcal.text) == null) {
      setState(() => _error = 'Type the calories, from 0 to 5000.');
      return;
    }
    for (final TextEditingController field in <TextEditingController>[
      _protein,
      _carbs,
      _fat,
    ]) {
      if (!_inRange(field.text, 500)) {
        setState(() => _error = 'Protein, carbs and fat go from 0 to 500 g.');
        return;
      }
    }

    final String trimmedName = name.length > 80
        ? name.substring(0, 80).trim()
        : name;
    final String amount = _amount.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final String shortAmount = amount.length > 30
        ? amount.substring(0, 30).trim()
        : amount;
    final int kcal = _number(_kcal.text)!.round();
    final double? protein = _oneDecimalOrNull(_number(_protein.text));
    final double? carbs = _oneDecimalOrNull(_number(_carbs.text));
    final double? fat = _oneDecimalOrNull(_number(_fat.text));

    setState(() {
      _saving = true;
      _error = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool laptop = LaptopLayout.of(context);
    final FoodRepository repo = ref.read(foodRepositoryProvider);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final String day = ref.read(appClockProvider).today();
    final String kind = _kind;
    // Values left empty are not listed, exactly as a pack that omits them.
    final String note = missingNutritionNote(
      Nutriments(
        kcal: kcal.toDouble(),
        proteinG: protein,
        carbsG: carbs,
        fatG: fat,
      ),
    );

    // A change keeps the item's servings: it is read from the meal watched in
    // build, so a step made while this sheet was open wins.
    final MealItem? current = _changing
        ? _itemIn(
            ref.read(mealBundleProvider(widget.item!.mealId)).value,
            widget.item!.id,
          )
        : null;
    if (_changing && current == null) {
      setState(() {
        _saving = false;
        _error = 'That item is gone.';
      });
      return;
    }

    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: laptop,
      history: history,
      write: () async {
        if (current == null) {
          await repo.createMeal(
            day: day,
            mealType: kind,
            note: note,
            source: 'user',
            items: <MealItemDraft>[
              MealItemDraft(
                name: shortAmount.isEmpty
                    ? trimmedName
                    : '$trimmedName, $shortAmount',
                kcal: kcal,
                proteinG: protein ?? 0,
                carbsG: carbs ?? 0,
                fatG: fat ?? 0,
                servings: 1,
              ),
            ],
          );
        } else {
          await repo.updateItem(
            current.copyWith(
              name: trimmedName,
              kcal: kcal,
              proteinG: protein ?? 0,
              carbsG: carbs ?? 0,
              fatG: fat ?? 0,
            ),
          );
        }
      },
      message: current == null
          ? '$trimmedName added to ${kind.toLowerCase()}'
          : '$trimmedName changed',
    );
    if (!mounted) return;
    if (action == null) {
      // The write failed: keep the sheet with what was typed.
      setState(() => _saving = false);
      return;
    }
    Navigator.of(context).pop(true);
  }

  Widget _header(AuroraTheme theme) {
    final AuroraColors c = theme.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                _changing ? 'Change values' : 'Add food',
                style: theme.text.title24.copyWith(color: c.ink),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _changing
                      ? 'For 1 serving.'
                      : 'Type the totals for the amount you had.',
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
          onPressed: _saving
              ? null
              : () => Navigator.of(widget.sheetContext).maybePop(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    const TextInputType decimal = TextInputType.numberWithOptions(
      decimal: true,
    );
    // Watched so a change saves against the item's servings as they are now,
    // not as they were when the sheet opened.
    if (_changing) ref.watch(mealBundleProvider(widget.item!.mealId));

    return AuroraSheetBody(
      header: _header(theme),
      footer: AuroraPillButton(
        label: _saving
            ? (_changing ? 'Saving…' : 'Adding…')
            : (_changing ? 'Save' : 'Add'),
        expanded: true,
        minHeight: 58,
        onPressed: _saving ? null : _save,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AuroraTextField(
            controller: _name,
            label: 'Name',
            hintText: 'Food name',
            semanticLabel: 'Food name',
            enabled: !_saving,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() => _error = null),
          ),
          if (!_changing) ...<Widget>[
            const SizedBox(height: 16),
            AuroraTextField(
              controller: _amount,
              label: 'Amount',
              hintText: 'Optional, such as 330 ml',
              semanticLabel: 'Amount',
              enabled: !_saving,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() => _error = null),
            ),
          ],
          const SizedBox(height: 16),
          AuroraTextField(
            controller: _kcal,
            label: 'Calories',
            hintText: 'kcal',
            semanticLabel: 'Calories',
            keyboardType: decimal,
            enabled: !_saving,
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 12),
          AuroraTextField(
            controller: _protein,
            label: 'Protein (g)',
            hintText: 'Optional',
            semanticLabel: 'Protein in grams',
            keyboardType: decimal,
            enabled: !_saving,
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 12),
          AuroraTextField(
            controller: _carbs,
            label: 'Carbs (g)',
            hintText: 'Optional',
            semanticLabel: 'Carbs in grams',
            keyboardType: decimal,
            enabled: !_saving,
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 12),
          AuroraTextField(
            controller: _fat,
            label: 'Fat (g)',
            hintText: 'Optional',
            semanticLabel: 'Fat in grams',
            keyboardType: decimal,
            enabled: !_saving,
            onChanged: (_) => setState(() => _error = null),
          ),
          if (!_changing) ...<Widget>[
            const SizedBox(height: 18),
            Text(
              'Counted as',
              style: theme.text.body15.copyWith(color: c.mute),
            ),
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
          ],
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: theme.text.body15.copyWith(color: c.red),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
