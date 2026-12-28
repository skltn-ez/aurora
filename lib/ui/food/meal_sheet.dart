/// The meal sheet: portions per item, the meal kind, and delete. Servings
/// step in halves like the design's `qty` stepper; the kind chips map to the
/// meal's `mealType`; deletes and removals get a toast with Undo through the
/// change history.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../money/money_undo.dart';
import '../shared/shared.dart';
import 'custom_food_sheet.dart';
import 'food_format.dart';
import 'food_providers.dart';
import 'food_sections.dart';

/// Opens the sheet for the meal [mealId]. Changes apply as they are made;
/// Done just closes.
Future<void> showMealSheet(BuildContext context, String mealId) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Edit meal',
    // The title and its close button stay put; only the items scroll.
    bodyScrolls: false,
    builder: (BuildContext sheetContext) =>
        _MealSheet(mealId: mealId, sheetContext: sheetContext),
  );
}

class _MealSheet extends ConsumerWidget {
  const _MealSheet({required this.mealId, required this.sheetContext});

  final String mealId;
  final BuildContext sheetContext;

  static const List<String> _kinds = <String>[
    'Breakfast',
    'Lunch',
    'Dinner',
    'Snack',
  ];

  String _title(Meal meal) {
    if (meal.mealType.isNotEmpty) return meal.mealType;
    if (meal.note.isNotEmpty) return meal.note;
    return 'Meal';
  }

  /// Runs one write. Returns true when it landed, so callers like Delete
  /// know whether to close; a failure already toasted its message.
  Future<bool> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(FoodRepository repo) write, {
    String? message,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool laptop = LaptopLayout.of(context);
    final FoodRepository repo = ref.read(foodRepositoryProvider);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    if (message == null) {
      try {
        await write(repo);
        return true;
      } catch (_) {
        if (context.mounted) {
          showMoneyToast(
            messenger,
            "Couldn't save that. Try again.",
            laptop: laptop,
          );
        }
        return false;
      }
    }
    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: laptop,
      history: history,
      write: () => write(repo),
      message: message,
    );
    return action != null;
  }

  /// The title row with its close button. It stays in place while the items
  /// below it scroll, so it is never cut in a straight line.
  Widget _headerRow(BuildContext context, String title, String? macros) {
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
              if (macros != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    macros,
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _CircleButton(
          icon: Icons.close,
          label: 'Close',
          onTap: () => Navigator.of(sheetContext).maybePop(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AsyncValue<MealBundle?> async = ref.watch(mealBundleProvider(mealId));

    // Loading, gone and error keep the title and its close button too, so the
    // sheet can always be closed.
    return async.when(
      loading: () => AuroraSheetBody(
        header: _headerRow(context, 'Meal', null),
        child: const Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (Object e, StackTrace s) => AuroraSheetBody(
        header: _headerRow(context, 'Meal', null),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            "Couldn't load this meal.",
            style: theme.text.body16.copyWith(color: c.mute),
          ),
        ),
      ),
      data: (MealBundle? bundle) {
        if (bundle == null) {
          return AuroraSheetBody(
            header: _headerRow(context, 'Meal', null),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'This meal is gone.',
                style: theme.text.body16.copyWith(color: c.mute),
              ),
            ),
          );
        }
        final Meal meal = bundle.meal;
        final FoodTotals totals = mealTotals(bundle);
        final String title = _title(meal);
        // Done and Delete both sit at the end, so the two stay in the
        // scrolling body in their usual order.
        return AuroraSheetBody(
          header: _headerRow(
            context,
            title,
            '${formatKcal(totals.kcal)} kcal, '
            '${formatKcal(totals.proteinG)} g protein, '
            '${formatKcal(totals.carbsG)} g carbs, '
            '${formatKcal(totals.fatG)} g fat',
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final MealItem item in bundle.items)
                _ItemBlock(
                  item: item,
                  onServings: (double servings) => _run(
                    context,
                    ref,
                    (FoodRepository repo) =>
                        repo.setServings(item.id, servings),
                  ),
                  onRemove: () => _run(
                    context,
                    ref,
                    (FoodRepository repo) => repo.deleteItem(item.id),
                    message: '${item.name} removed',
                  ),
                  onChange: () async {
                    final bool saved = await showCustomFoodSheet(
                      context,
                      item: item,
                    );
                    // The toast's Undo sits behind this sheet, so close it.
                    if (saved && sheetContext.mounted) {
                      Navigator.of(sheetContext).pop();
                    }
                  },
                ),
              const SizedBox(height: 4),
              Text(
                'Counted as',
                style: theme.text.body15.copyWith(color: c.mute),
              ),
              const SizedBox(height: 8),
              AuroraHorizontalScroll(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final String kind in _kinds) ...<Widget>[
                        _KindChip(
                          label: kind,
                          selected: meal.mealType == kind,
                          onTap: meal.mealType == kind
                              ? null
                              : () => _run(
                                  context,
                                  ref,
                                  (FoodRepository repo) => repo.updateMeal(
                                    meal.copyWith(mealType: kind),
                                  ),
                                ),
                        ),
                        if (kind != _kinds.last) const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              AuroraPillButton(
                label: 'Done',
                expanded: true,
                onPressed: () => Navigator.of(sheetContext).maybePop(),
              ),
              const SizedBox(height: 8),
              Center(
                child: AuroraPillButton(
                  label: 'Delete',
                  kind: AuroraPillButtonKind.danger,
                  minHeight: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  onPressed: () async {
                    final bool done = await _run(
                      context,
                      ref,
                      (FoodRepository repo) => repo.deleteMeal(mealId),
                      message: '$title deleted',
                    );
                    // A failed delete keeps the sheet open.
                    if (done && sheetContext.mounted) {
                      Navigator.of(sheetContext).maybePop();
                    }
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ItemBlock extends StatelessWidget {
  const _ItemBlock({
    required this.item,
    required this.onServings,
    required this.onRemove,
    required this.onChange,
  });

  final MealItem item;
  final ValueChanged<double> onServings;
  final VoidCallback onRemove;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final double kcal = item.kcal * item.servings;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: AuroraPressable(
              semanticLabel: 'Change values of ${item.name}',
              semanticHint: 'Opens the values you typed',
              onTap: onChange,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        item.name,
                        style: theme.text.body16.copyWith(
                          color: c.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${formatKcal(kcal)} kcal',
                        style: theme.text.body15.copyWith(color: c.mute2),
                      ),
                      Text(
                        'Change values',
                        style: theme.text.link.copyWith(color: c.link),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _Stepper(
            value: item.servings,
            onChanged: onServings,
            label: item.name,
          ),
          _CircleButton(
            icon: Icons.close,
            label: 'Remove ${item.name}',
            onTap: onRemove,
          ),
        ],
      ),
    );
  }
}

/// The design's minus / value / plus stepper, stepping by 0.5 servings and
/// never going below 0.5.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    Widget button(IconData icon, String semantic, double next, bool enabled) {
      return _CircleButton(
        icon: icon,
        label: semantic,
        onTap: enabled ? () => onChanged(next) : null,
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        button(
          Icons.remove,
          'Less, servings of $label',
          (value - 0.5) < 0.5 ? value : value - 0.5,
          value > 0.5,
        ),
        SizedBox(
          width: 48,
          child: Text(
            formatServings(value),
            textAlign: TextAlign.center,
            style: theme.text.body16.copyWith(
              color: c.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        button(Icons.add, 'More, servings of $label', value + 0.5, true),
      ],
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: 'Counted as $label',
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.pill : c.soft,
          borderRadius: BorderRadius.circular(theme.radii.pill),
        ),
        child: Text(
          label,
          style: theme.text.body15.copyWith(
            color: selected ? c.onpill : c.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: label,
      enabled: onTap != null,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: c.soft, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon(icon, size: 18, color: c.ink),
      ),
    );
  }
}
