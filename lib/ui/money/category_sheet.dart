/// The new/edit category sheet from the design: a name field, a monthly
/// limit stepper for expense categories, Save, and Delete for a category the
/// person made. Returns the saved [Category] so a caller (the spend sheet's
/// Add button) can pick it.
library;

import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'limit_sheet.dart';
import 'money_format.dart';
import 'money_providers.dart';
import 'money_undo.dart';

/// How far one tap on the limit stepper moves it: Rs 500 in minor units.
const int _limitStepMinor = 50000;

/// Where the minus button stops, Rs 500 — the design's floor. A typed limit
/// may be lower.
const int _limitFloorMinor = 50000;

/// Opens the category sheet. [categoryId] edits that category; without it a
/// new one is made, as [kind] ('expense' or 'income').
Future<Category?> showCategorySheet(
  BuildContext context, {
  String? categoryId,
  String kind = 'expense',
}) {
  return showAuroraBottomSheet<Category?>(
    context: context,
    semanticLabel: categoryId == null ? 'New category' : 'Edit category',
    // The title and its close button stay put; only the fields scroll.
    bodyScrolls: false,
    builder: (BuildContext sheetContext) =>
        _CategorySheet(categoryId: categoryId, kind: kind),
  );
}

class _CategorySheet extends ConsumerStatefulWidget {
  const _CategorySheet({this.categoryId, this.kind = 'expense'});

  final String? categoryId;
  final String kind;

  @override
  ConsumerState<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends ConsumerState<_CategorySheet> {
  final TextEditingController _name = TextEditingController();
  int? _limitMinor;
  String? _error;
  bool _busy = false;
  bool _seeded = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Category? _existing(List<Category> cats) {
    final String? id = widget.categoryId;
    if (id == null) return null;
    for (final Category cat in cats) {
      if (cat.id == id) return cat;
    }
    return null;
  }

  void _seed(Category? existing) {
    if (_seeded) return;
    _seeded = true;
    _name.text = existing?.name ?? '';
    // A new expense category starts at Rs 2,000, as the design does.
    _limitMinor = existing != null
        ? existing.monthlyLimitMinor
        : widget.kind == 'expense'
        ? 200000
        : null;
  }

  Future<void> _typeLimit(int current, String currency) async {
    final int? typed = await showLimitSheet(
      context,
      name: _name.text.trim(),
      currentMinor: current,
      currency: currency,
    );
    if (typed == null || !mounted) return;
    setState(() => _limitMinor = typed);
  }

  bool _taken(List<Category> cats, String kind, String name) {
    final String lower = name.toLowerCase();
    for (final Category cat in cats) {
      if (cat.kind == kind &&
          cat.id != widget.categoryId &&
          cat.name.toLowerCase() == lower) {
        return true;
      }
    }
    return false;
  }

  String _cta(List<Category> cats, String kind) {
    final String name = _name.text.trim();
    if (name.isEmpty) return 'Give it a name first';
    if (_taken(cats, kind, name)) return 'You already have $name';
    return widget.categoryId == null ? 'Add $name' : 'Save $name';
  }

  Future<void> _save(List<Category> cats, Category? existing) async {
    if (_busy) return;
    final String kind = existing?.kind ?? widget.kind;
    final String name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give it a name first.');
      return;
    }
    if (_taken(cats, kind, name)) {
      setState(() => _error = 'You already have $name.');
      return;
    }
    final bool isExpense = kind == 'expense';
    final Value<int?> limit = Value<int?>(isExpense ? _limitMinor : null);
    // Nothing changed: close without writing a change the user did not make.
    if (existing != null &&
        name == existing.name &&
        limit.value == existing.monthlyLimitMinor) {
      Navigator.of(context).pop(existing);
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final MoneyRepository repo = ref.read(moneyRepositoryProvider);
    Category? saved;
    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () async {
        if (existing == null) {
          saved = await repo.createCategory(
            name: name,
            kind: kind,
            monthlyLimitMinor: limit.value,
          );
        } else {
          saved = existing.copyWith(name: name, monthlyLimitMinor: limit);
          await repo.updateCategory(saved!);
        }
      },
      message: existing == null ? '$name added' : '$name saved',
    );
    if (!mounted) return;
    // A failed save keeps the sheet open.
    if (action == null) {
      setState(() => _busy = false);
      return;
    }
    Navigator.of(context).pop(saved);
  }

  /// Deletes a category the person made. Built-in categories stay: their
  /// rows are the app's own. Spending moves to Fun inside the repository,
  /// and Undo brings the category and its transactions back.
  Future<void> _delete(Category cat, List<Category> cats) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool laptop = LaptopLayout.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final MoneyRepository repo = ref.read(moneyRepositoryProvider);
    // The repository moves expense spending to 'fun'; say so when it will.
    String moved = '';
    try {
      final List<MoneyTransaction> txs = await repo.watchTransactions().first;
      final bool anyMoved = txs.any(
        (MoneyTransaction tx) =>
            tx.categoryId == cat.id && tx.kind == 'expense',
      );
      if (anyMoved) {
        if (cat.id == 'fun') {
          moved = ', spending uncategorized';
        } else {
          String funName = 'Fun';
          for (final Category c in cats) {
            if (c.id == 'fun') funName = c.name;
          }
          moved = ', spending moved to $funName';
        }
      }
    } catch (_) {
      // The count is only for the toast; deleting still works without it.
    }
    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: laptop,
      history: history,
      write: () => repo.deleteCategory(cat.id),
      message: '${cat.name} removed$moved',
      failureMessage: "Couldn't remove ${cat.name}. Try again.",
    );
    if (!mounted) return;
    if (action == null) {
      setState(() => _busy = false);
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String currency = ref.watch(currencyProvider);
    final AsyncValue<List<Category>> catsAsync = ref.watch(categoriesProvider);
    final List<Category> cats = catsAsync.value ?? const <Category>[];
    final Category? existing = _existing(cats);
    final String kind = existing?.kind ?? widget.kind;
    final bool loading = widget.categoryId != null && catsAsync.value == null;
    final bool gone =
        widget.categoryId != null &&
        catsAsync.value != null &&
        existing == null;
    if (!loading && !gone) _seed(existing);
    final bool isExpense = kind == 'expense';
    final int limitShown = _limitMinor ?? 0;

    // Delete sits under Save for a category the person made, so with it there
    // are two buttons at the end and both scroll. Otherwise Save is the one
    // main button and it stays in place.
    final bool twoButtons =
        !loading && !gone && existing != null && !existing.builtin;
    final Widget? save = loading || gone
        ? null
        : AuroraPillButton(
            label: _cta(cats, kind),
            expanded: true,
            minHeight: 56,
            onPressed: _busy ? null : () => _save(cats, existing),
          );

    return AuroraSheetBody(
      header: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              widget.categoryId == null ? 'New category' : 'Edit category',
              style: theme.text.title24.copyWith(color: c.ink),
            ),
          ),
          AuroraIconButton(
            icon: Icon(Icons.close, size: 18, color: c.ink),
            semanticLabel: 'Close',
            onPressed: () => Navigator.of(context).pop(),
            backgroundColor: c.soft,
            foregroundColor: c.ink,
            iconSize: 18,
            visualSize: 44,
          ),
        ],
      ),
      footer: twoButtons ? null : save,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (gone)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'This category is gone.',
                style: theme.text.body16.copyWith(color: c.mute),
              ),
            )
          else ...<Widget>[
            AuroraTextField(
              controller: _name,
              hintText: isExpense
                  ? 'Pets, health, gifts…'
                  : 'Rent, tutoring, refunds…',
              semanticLabel: 'Category name',
              onChanged: (_) {
                // The save button's label follows the typed name.
                setState(() => _error = null);
              },
              style: theme.text.input17,
              borderRadius: 20,
              minHeight: 54,
              errorText: _error,
            ),
            if (isExpense) ...<Widget>[
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Monthly limit',
                      style: theme.text.body16.copyWith(
                        color: c.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Flexible(
                    child: AuroraStepper(
                      value: formatMinor(limitShown, currency: currency),
                      semanticLabel: 'monthly limit',
                      valueMinWidth: 84,
                      onValueTap: () => _typeLimit(limitShown, currency),
                      onDecrease: limitShown <= _limitFloorMinor
                          ? null
                          : () => setState(
                              () => _limitMinor = math.max(
                                _limitFloorMinor,
                                limitShown - _limitStepMinor,
                              ),
                            ),
                      onIncrease: () => setState(
                        () => _limitMinor = limitShown + _limitStepMinor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (twoButtons) ...<Widget>[
              const SizedBox(height: 16),
              save!,
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: AuroraPressable(
                  onTap: _busy ? null : () => _delete(existing, cats),
                  semanticLabel: 'Delete ${existing.name}',
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Text(
                        'Delete',
                        style: theme.text.link.copyWith(color: c.red),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
