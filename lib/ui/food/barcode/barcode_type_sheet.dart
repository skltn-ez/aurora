/// "Type it in": the values from the pack for a code the database does not
/// know. The saved product is remembered on the phone and then shown in the
/// result sheet like a looked-up one.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../platform/barcode/barcode.dart';
import '../../shared/shared.dart';

/// Opens the typing sheet. Returns the saved product, or null when closed.
///
/// [initial] prefills the fields for "Change values". [save] stores it.
Future<FoodProduct?> showBarcodeTypeSheet(
  BuildContext context, {
  required String code,
  FoodProduct? initial,
  required Future<void> Function(FoodProduct) save,
}) {
  return showAuroraBottomSheet<FoodProduct>(
    context: context,
    semanticLabel: initial == null ? 'Type it in' : 'Change values',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) => _BarcodeTypeSheet(
      code: code,
      initial: initial,
      save: save,
      sheetContext: sheetContext,
    ),
  );
}

enum _Basis { per100g, per100ml, perServing }

final class _BarcodeTypeSheet extends ConsumerStatefulWidget {
  const _BarcodeTypeSheet({
    required this.code,
    required this.initial,
    required this.save,
    required this.sheetContext,
  });

  final String code;
  final FoodProduct? initial;
  final Future<void> Function(FoodProduct) save;
  final BuildContext sheetContext;

  @override
  ConsumerState<_BarcodeTypeSheet> createState() => _BarcodeTypeSheetState();
}

class _BarcodeTypeSheetState extends ConsumerState<_BarcodeTypeSheet> {
  late final TextEditingController _name;
  late final TextEditingController _kcal;
  late final TextEditingController _protein;
  late final TextEditingController _carbs;
  late final TextEditingController _fat;
  late final TextEditingController _servingSize;
  late _Basis _basis;

  /// The unit a serving is measured in: grams or millilitres. A pack in ml
  /// (a can, a bottle) needs the millilitre column; the rest are grams.
  late String _unit;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final FoodProduct? p = widget.initial;
    final Nutriments? base = p == null ? null : (p.per100 ?? p.perServing);
    _basis = p?.per100 != null
        ? (p!.unitOfServing == 'ml' ? _Basis.per100ml : _Basis.per100g)
        : _Basis.perServing;
    _unit = p?.unitOfServing ?? 'g';
    _name = TextEditingController(text: p?.name ?? '');
    _kcal = TextEditingController(text: _text(base?.kcal));
    _protein = TextEditingController(text: _text(base?.proteinG));
    _carbs = TextEditingController(text: _text(base?.carbsG));
    _fat = TextEditingController(text: _text(base?.fatG));
    _servingSize = TextEditingController(text: _text(p?.servingGrams));
  }

  static String _text(double? value) =>
      value == null ? '' : formatProductNumber(value);

  @override
  void dispose() {
    _name.dispose();
    _kcal.dispose();
    _protein.dispose();
    _carbs.dispose();
    _fat.dispose();
    _servingSize.dispose();
    super.dispose();
  }

  double? _number(TextEditingController controller) {
    final String text = controller.text.trim().replaceAll(',', '.');
    if (text.isEmpty) return null;
    return double.tryParse(text);
  }

  Future<void> _save() async {
    if (_saving) return;
    final String name = _name.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give the food a name.');
      return;
    }
    final bool perServing = _basis == _Basis.perServing;
    final double kcalLimit = perServing ? 5000 : 1000;
    final double gramLimit = perServing ? 500 : 100;
    final double? kcal = _number(_kcal);
    if (kcal == null || !kcal.isFinite || kcal < 0 || kcal > kcalLimit) {
      setState(
        () => _error = 'Type the calories, from 0 to ${kcalLimit.round()}.',
      );
      return;
    }
    final double? protein = _number(_protein);
    final double? carbs = _number(_carbs);
    final double? fat = _number(_fat);
    for (final double? value in <double?>[protein, carbs, fat]) {
      if (value != null &&
          (!value.isFinite || value < 0 || value > gramLimit)) {
        setState(
          () => _error =
              'Protein, carbs and fat go from 0 to ${gramLimit.round()} g.',
        );
        return;
      }
    }
    final double? serving = _number(_servingSize);
    if (serving != null && (!serving.isFinite || serving <= 0)) {
      setState(() => _error = 'The serving size must be more than 0.');
      return;
    }
    final FoodProduct? initial = widget.initial;
    final String unit = switch (_basis) {
      _Basis.per100g => 'g',
      _Basis.per100ml => 'ml',
      _Basis.perServing => _unit,
    };
    final Nutriments nutrients = Nutriments(
      kcal: kcal,
      proteinG: protein,
      carbsG: carbs,
      fatG: fat,
    );
    final FoodProduct product = FoodProduct(
      code: widget.code,
      name: name.length > 80 ? name.substring(0, 80).trim() : name,
      brand: initial?.brand ?? '',
      packSize: initial?.packSize ?? '',
      packGrams: initial?.packGrams,
      unit: unit,
      servingGrams: perServing ? serving : (serving ?? initial?.servingGrams),
      per100: perServing ? null : nutrients,
      perServing: perServing ? nutrients : null,
      userTyped: true,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(product);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = "Couldn't save that. Try again.";
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(product);
  }

  /// `1 serving (330 ml) is 660 kcal.` while a per-100 basis has both the
  /// calories and the serving size, so the trap of a whole-can column shows
  /// up before saving. Null when either is missing or out of range.
  String? _previewLine(String unit) {
    if (_basis == _Basis.perServing) return null;
    final double? kcal = _number(_kcal);
    final double? serving = _number(_servingSize);
    if (kcal == null || serving == null) return null;
    if (!kcal.isFinite || kcal < 0 || kcal > 1000) return null;
    if (!serving.isFinite || serving <= 0 || serving > 5000) return null;
    final double total = kcal * serving / 100;
    return '1 serving (${formatProductNumber(serving)} $unit) is '
        '${formatProductNumber(total.roundToDouble())} kcal.';
  }

  Widget _header(AuroraTheme theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Text(
            widget.initial == null ? 'Type it in' : 'Change values',
            style: theme.text.title24.copyWith(color: theme.colors.ink),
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
    final bool perServing = _basis == _Basis.perServing;
    final String unit = _basis == _Basis.per100ml ? 'ml' : 'g';

    return AuroraSheetBody(
      header: _header(theme),
      footer: AuroraPillButton(
        label: _saving ? 'Saving…' : 'Save',
        expanded: true,
        minHeight: 56,
        onPressed: _saving ? null : _save,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            'Use the values printed on the pack.',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
          const SizedBox(height: 16),
          AuroraTextField(
            controller: _name,
            label: 'Name',
            hintText: 'Food name',
            semanticLabel: 'Food name',
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          Text('Values are', style: theme.text.body15.copyWith(color: c.mute)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              AuroraChip(
                label: 'Per 100 g',
                selected: _basis == _Basis.per100g,
                semanticLabel: 'Values per 100 g',
                onPressed: () => setState(() => _basis = _Basis.per100g),
              ),
              AuroraChip(
                label: 'Per 100 ml',
                selected: _basis == _Basis.per100ml,
                semanticLabel: 'Values per 100 ml',
                onPressed: () => setState(() => _basis = _Basis.per100ml),
              ),
              AuroraChip(
                label: 'Per serving',
                selected: perServing,
                semanticLabel: 'Values per serving',
                onPressed: () => setState(() => _basis = _Basis.perServing),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            perServing
                ? 'Use this when the calories are for the whole can, packet '
                      'or portion.'
                : 'Use the column for 100 $unit on the pack. If the calories '
                      'are for the whole can or packet, choose Per serving.',
            style: theme.text.body14.copyWith(color: c.mute),
          ),
          const SizedBox(height: 16),
          AuroraTextField(
            controller: _kcal,
            label: 'Calories',
            hintText: perServing ? 'kcal per serving' : 'kcal per 100 $unit',
            semanticLabel: 'Calories',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          AuroraTextField(
            controller: _protein,
            label: 'Protein (g)',
            hintText: 'Optional',
            semanticLabel: 'Protein in grams',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          AuroraTextField(
            controller: _carbs,
            label: 'Carbs (g)',
            hintText: 'Optional',
            semanticLabel: 'Carbs in grams',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          AuroraTextField(
            controller: _fat,
            label: 'Fat (g)',
            hintText: 'Optional',
            semanticLabel: 'Fat in grams',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          if (perServing) ...<Widget>[
            Wrap(
              spacing: 8,
              children: <Widget>[
                AuroraChip(
                  label: 'g',
                  selected: _unit == 'g',
                  semanticLabel: 'Serving size in grams',
                  onPressed: () => setState(() => _unit = 'g'),
                ),
                AuroraChip(
                  label: 'ml',
                  selected: _unit == 'ml',
                  semanticLabel: 'Serving size in millilitres',
                  onPressed: () => setState(() => _unit = 'ml'),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          AuroraTextField(
            controller: _servingSize,
            label: 'Serving size ($unit)',
            hintText: 'Optional',
            semanticLabel: 'Serving size in $unit',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          if (_previewLine(unit) case final String line)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                line,
                style: theme.text.body14.copyWith(color: c.mute),
              ),
            ),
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
