/// Settings > Money: currency pick, a monthly-limit stepper per expense
/// category, removable income categories the user added, and New category.
library;

import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../money/category_sheet.dart';
import '../money/limit_sheet.dart';
import '../money/money_format.dart';
import '../money/money_providers.dart';
import '../shared/shared.dart';
import 'settings_panes_a.dart';
import 'settings_rows.dart';
import 'settings_undo.dart';
import 'settings_values.dart';

/// One tap on a category limit: 500 major units, in minor units.
const int _limitStepMinor = 50000;

/// Where the minus button stops, matching the category sheet. A typed limit
/// may be lower.
const int _limitFloorMinor = 50000;

/// Settings > Money.
class MoneyPane extends ConsumerWidget {
  const MoneyPane({super.key, required this.v});

  final SettingsValues v;

  Future<void> _dropExpense(
    BuildContext context,
    WidgetRef ref,
    Category cat,
    List<Category> cats,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final MoneyRepository repo = ref.read(moneyRepositoryProvider);
    String moved = '';
    try {
      final List<MoneyTransaction> txs = await repo.watchTransactions().first;
      if (txs.any(
        (MoneyTransaction tx) =>
            tx.categoryId == cat.id && tx.kind == 'expense',
      )) {
        String funName = 'Fun';
        for (final Category c in cats) {
          if (c.id == 'fun') funName = c.name;
        }
        moved = cat.id == 'fun'
            ? ', spending uncategorized'
            : ', spending moved to $funName';
      }
    } catch (_) {
      // The suffix is only for the toast; deleting still works.
    }
    await trackedSettingsWrite(
      messenger: messenger,
      history: history,
      write: () => repo.deleteCategory(cat.id),
      message: '${cat.name} removed$moved',
      failureMessage: "Couldn't remove ${cat.name}. Try again.",
    );
  }

  Future<void> _dropIncome(
    BuildContext context,
    WidgetRef ref,
    Category cat,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final MoneyRepository repo = ref.read(moneyRepositoryProvider);
    await trackedSettingsWrite(
      messenger: messenger,
      history: history,
      write: () => repo.deleteCategory(cat.id),
      message: '${cat.name} removed',
      failureMessage: "Couldn't remove ${cat.name}. Try again.",
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String currency = ref.watch(currencyProvider);
    final List<Category> cats =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final List<Category> expenses = <Category>[
      for (final Category c in cats)
        if (c.kind == 'expense') c,
    ];
    final List<Category> incomes = <Category>[
      for (final Category c in cats)
        if (c.kind == 'income' && !c.builtin) c,
    ];
    final int budget = expenses.fold<int>(
      0,
      (int sum, Category c) => sum + (c.monthlyLimitMinor ?? 0),
    );

    final List<Widget> rows = <Widget>[
      SettingsPickRow<String>(
        label: 'Currency',
        options: const <AuroraSegmentedOption<String>>[
          AuroraSegmentedOption<String>(value: 'Rs', label: 'Rs'),
          AuroraSegmentedOption<String>(value: '\$', label: '\$'),
          AuroraSegmentedOption<String>(value: '€', label: '€'),
          AuroraSegmentedOption<String>(value: '£', label: '£'),
        ],
        selected: currency,
        onSelected: (String c) => v.setString(SettingKeys.currency, c),
      ),
    ];
    for (final Category cat in expenses) {
      final int limit = cat.monthlyLimitMinor ?? 0;
      rows.add(
        SettingsStepperRow(
          label: cat.name,
          value: formatMinor(limit, currency: currency),
          onValueTap: () => _typeLimit(context, ref, cat, limit, currency),
          removeLabel: cat.builtin ? null : 'Remove',
          onRemove: cat.builtin
              ? null
              : () => _dropExpense(context, ref, cat, cats),
          onDecrease: limit <= _limitFloorMinor
              ? null
              : () => _saveLimit(
                  context,
                  ref,
                  cat,
                  math.max(_limitFloorMinor, limit - _limitStepMinor),
                  currency,
                ),
          onIncrease: () =>
              _saveLimit(context, ref, cat, limit + _limitStepMinor, currency),
        ),
      );
    }
    for (final Category cat in incomes) {
      rows.add(
        SettingsActionRow(
          label: cat.name,
          sub: 'Income category',
          cta: 'Remove',
          danger: true,
          onTap: () => _dropIncome(context, ref, cat),
        ),
      );
    }
    rows.add(
      SettingsActionRow(
        label: 'New category',
        sub: 'With its own monthly limit',
        cta: 'Add',
        onTap: () => showCategorySheet(context),
      ),
    );

    return settingsPaneBody(
      rows,
      'Your monthly budget is these limits added up: '
      '${formatMinor(budget, currency: currency)}.',
    );
  }

  /// Lets the person type the limit instead of stepping to it.
  Future<void> _typeLimit(
    BuildContext context,
    WidgetRef ref,
    Category cat,
    int current,
    String currency,
  ) async {
    final int? typed = await showLimitSheet(
      context,
      name: cat.name,
      currentMinor: current,
      currency: currency,
    );
    if (typed == null || typed == current || !context.mounted) return;
    await _saveLimit(context, ref, cat, typed, currency);
  }

  Future<void> _saveLimit(
    BuildContext context,
    WidgetRef ref,
    Category cat,
    int next,
    String currency,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final MoneyRepository repo = ref.read(moneyRepositoryProvider);
    await trackedSettingsWrite(
      messenger: messenger,
      history: history,
      write: () => repo.updateCategory(
        cat.copyWith(monthlyLimitMinor: Value<int?>(next)),
      ),
      message: '${cat.name} limit ${formatMinor(next, currency: currency)}',
      failureMessage: "Couldn't save that. Try again.",
    );
  }
}
