/// The sheet for adding spending or income, and — with [existing] — for
/// editing a transaction from Latest. Mirrors the design's spend sheet:
/// Expense/Income pills, a big amount field, a what-for field that can keep
/// its words as a category, category chips with an Add button, and Delete
/// when editing.
library;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'category_sheet.dart';
import 'money_format.dart';
import 'money_providers.dart';
import 'money_sheet_parts.dart';
import 'money_undo.dart';

/// Opens the spending/income sheet. [existing] edits that transaction instead
/// of adding a new one.
Future<void> showAddMoneySheet(
  BuildContext context, {
  MoneyTransaction? existing,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: existing == null ? 'Add money' : 'Edit transaction',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) => _AddMoneySheet(existing: existing),
  );
}

class _AddMoneySheet extends ConsumerStatefulWidget {
  const _AddMoneySheet({this.existing});

  final MoneyTransaction? existing;

  @override
  ConsumerState<_AddMoneySheet> createState() => _AddMoneySheetState();
}

class _AddMoneySheetState extends ConsumerState<_AddMoneySheet> {
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _what = TextEditingController();

  /// The picked category per direction, so toggling Expense/Income keeps
  /// each side's choice like the design does.
  final Map<String, String?> _picked = <String, String?>{
    'expense': null,
    'income': null,
  };

  late String _kind;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final MoneyTransaction? tx = widget.existing;
    _kind = tx != null && tx.kind == 'income' ? 'income' : 'expense';
    if (tx != null) {
      _amount.text = majorAmountText(tx.amountMinor);
      _what.text = tx.note;
      _picked[_kind] = tx.categoryId;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _what.dispose();
    super.dispose();
  }

  static List<Category> _ofKind(List<Category> cats, String kind) =>
      cats.where((Category cat) => cat.kind == kind).toList(growable: false);

  /// The category the chips show as picked: the explicit pick while it still
  /// exists, else the first category of this kind.
  String? _catId(List<Category> cats) {
    final String? picked = _picked[_kind];
    if (picked != null &&
        cats.any((Category cat) => cat.id == picked && cat.kind == _kind)) {
      return picked;
    }
    final List<Category> list = _ofKind(cats, _kind);
    return list.isEmpty ? null : list.first.id;
  }

  /// The typed words as a new category name, or null when they are empty or
  /// already name a category — the design's "keep" rule.
  String? _keepName(List<Category> cats) {
    String name = _what.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.length > 20) name = name.substring(0, 20).trim();
    if (name.isEmpty) return null;
    name = name[0].toUpperCase() + name.substring(1);
    final bool known = _ofKind(
      cats,
      _kind,
    ).any((Category cat) => cat.name.toLowerCase() == name.toLowerCase());
    return known ? null : name;
  }

  void _onAmount(String value) {
    // The design only lets digits, commas and dots through.
    final String cleaned = value.replaceAll(RegExp(r'[^\d.,]'), '');
    if (cleaned != value) {
      _amount.value = TextEditingValue(
        text: cleaned,
        selection: TextSelection.collapsed(offset: cleaned.length),
      );
    }
    // The save button's label follows the typed amount.
    setState(() => _error = null);
  }

  void _onWhat(String value) {
    // Typing the name of a category the person made picks it, as the design
    // does for its own categories.
    final String lower = value.toLowerCase();
    final List<Category> cats =
        ref.read(categoriesProvider).value ?? const <Category>[];
    for (final Category cat in _ofKind(cats, _kind)) {
      if (!cat.builtin &&
          cat.name.isNotEmpty &&
          lower.contains(cat.name.toLowerCase())) {
        if (_picked[_kind] != cat.id) {
          setState(() => _picked[_kind] = cat.id);
        }
        break;
      }
    }
    // The keep-as-category suffix and the save title follow the words.
    setState(() {});
  }

  String _title(List<Category> cats) {
    final String what = _what.text.trim();
    if (what.isNotEmpty) return what;
    final String? id = _catId(cats);
    for (final Category cat in cats) {
      if (cat.id == id) return cat.name;
    }
    return _kind == 'income' ? 'Income' : 'Spending';
  }

  Future<void> _save() async {
    if (_busy) return;
    final AmountResult parsed = parseAmount(_amount.text);
    if (parsed is AmountError) {
      setState(() => _error = parsed.message);
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    final int minor = (parsed as AmountOk).minor;
    final List<Category> cats =
        ref.read(categoriesProvider).value ?? const <Category>[];
    final String? catId = _catId(cats);
    final String note = _what.text.trim();
    final String title = _title(cats);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final MoneyRepository repo = ref.read(moneyRepositoryProvider);
    final String currency = ref.read(currencyProvider);
    final String today = ref.read(appClockProvider).today();
    final String amount = formatMinor(minor, currency: currency);
    final MoneyTransaction? existing = widget.existing;

    if (existing == null) {
      final UndoableAction? action = await trackedWrite(
        messenger: messenger,
        laptop: LaptopLayout.of(context),
        history: history,
        write: () => repo.addTransaction(
          day: today,
          kind: _kind,
          amountMinor: minor,
          categoryId: catId,
          note: note,
        ),
        message: '$title added, $amount',
        failureMessage: "Couldn't add that. Try again.",
      );
      if (!mounted) return;
      // A failed save keeps the sheet open with the typed text.
      if (action == null) {
        setState(() => _busy = false);
        return;
      }
      Navigator.of(context).pop();
      return;
    }

    // Nothing changed: close without writing a change the user did not make.
    if (_kind == existing.kind &&
        minor == existing.amountMinor &&
        catId == existing.categoryId &&
        note == existing.note) {
      Navigator.of(context).pop();
      return;
    }
    // One logged change on the same row: the id, the bill link (`source`)
    // and the creation time all survive the edit.
    final MoneyTransaction updated = existing.copyWith(
      kind: _kind,
      amountMinor: minor,
      categoryId: Value<String?>(catId),
      note: note,
    );
    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () => repo.updateTransaction(updated),
      message: '$title saved, $amount',
      failureMessage: "Couldn't save that. Try again.",
    );
    if (!mounted) return;
    if (action == null) {
      setState(() => _busy = false);
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final MoneyTransaction? existing = widget.existing;
    if (existing == null || _busy) return;
    setState(() => _busy = true);
    final List<Category> cats =
        ref.read(categoriesProvider).value ?? const <Category>[];
    final String title = _title(cats);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: ref.read(historyRepositoryProvider),
      write: () =>
          ref.read(moneyRepositoryProvider).deleteTransaction(existing.id),
      message: '$title deleted',
      failureMessage: "Couldn't delete that. Try again.",
    );
    if (!mounted) return;
    // A failed delete keeps the sheet open so the text is not lost.
    if (action == null) {
      setState(() => _busy = false);
      return;
    }
    Navigator.of(context).pop();
  }

  /// Saves the typed words as a new category of this kind and picks it, the
  /// design's one-tap "keep". Expense categories start with a Rs 2,000 limit.
  Future<void> _keep(List<Category> cats, String name) async {
    final bool laptop = LaptopLayout.of(context);
    try {
      final Category cat = await ref
          .read(moneyRepositoryProvider)
          .createCategory(
            name: name,
            kind: _kind,
            monthlyLimitMinor: _kind == 'expense' ? 200000 : null,
          );
      if (mounted) setState(() => _picked[_kind] = cat.id);
    } catch (_) {
      if (mounted) {
        showMoneyToast(
          ScaffoldMessenger.of(context),
          "Couldn't add the category. Try again.",
          laptop: laptop,
        );
      }
    }
  }

  Future<void> _addCategory() async {
    final Category? cat = await showCategorySheet(context, kind: _kind);
    if (cat != null && mounted) {
      setState(() => _picked[_kind] = cat.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String currency = ref.watch(currencyProvider);
    final List<Category> cats =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final List<Category> kindCats = _ofKind(cats, _kind);
    final String? catId = _catId(cats);
    final String? keepName = _keepName(cats);
    final AmountResult parsed = parseAmount(_amount.text);
    final String cta = parsed is AmountOk
        ? '${widget.existing == null ? 'Add' : 'Save'} '
              '${formatMinor(parsed.minor, currency: currency)}'
        : 'Type an amount first';
    final String head = widget.existing != null
        ? 'Edit'
        : _kind == 'income'
        ? 'Add income'
        : 'Add expense';

    final Widget saveButton = AuroraPillButton(
      label: cta,
      expanded: true,
      minHeight: 56,
      onPressed: _busy ? null : _save,
    );
    // Editing puts a Delete link under Save: two buttons at the end, so they
    // both scroll with the fields and keep their order.
    final bool withDelete = widget.existing != null;

    return AuroraSheetBody(
      header: MoneySheetHeader(
        title: head,
        onClose: () => Navigator.of(context).pop(),
      ),
      footer: withDelete ? null : saveButton,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AuroraSegmentedOptions<String>(
            options: const <AuroraSegmentedOption<String>>[
              AuroraSegmentedOption<String>(value: 'expense', label: 'Expense'),
              AuroraSegmentedOption<String>(value: 'income', label: 'Income'),
            ],
            selected: _kind,
            onSelected: (String kind) {
              if (kind == _kind) return;
              setState(() => _kind = kind);
            },
          ),
          const SizedBox(height: 16),
          AuroraTextField(
            controller: _amount,
            hintText: '0',
            semanticLabel: 'Amount',
            keyboardType: TextInputType.numberWithOptions(decimal: true),
            onChanged: _onAmount,
            style: theme.text.amount34,
            prefix: Text(
              currency,
              style: theme.text.amount34.copyWith(color: c.mute),
            ),
            borderRadius: 22,
            minHeight: 72,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            errorText: _error,
          ),
          const SizedBox(height: 16),
          AuroraTextField(
            controller: _what,
            hintText: _kind == 'income' ? 'Where from?' : 'What for?',
            semanticLabel: 'What it was for',
            onChanged: _onWhat,
            style: theme.text.input17,
            borderRadius: 20,
            minHeight: 54,
            suffix: keepName == null
                ? null
                : AuroraIconButton(
                    icon: Icon(Icons.add, size: 16, color: c.onpill),
                    semanticLabel: 'Save $keepName as a category',
                    onPressed: _busy ? null : () => _keep(cats, keepName),
                    backgroundColor: c.pill,
                    foregroundColor: c.onpill,
                    iconSize: 16,
                    visualSize: 44,
                  ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final Category cat in kindCats)
                MoneyCategoryChip(
                  label: cat.name,
                  on: cat.id == catId,
                  onTap: _busy
                      ? null
                      : () => setState(() => _picked[_kind] = cat.id),
                ),
              MoneyAddCategoryChip(onTap: _busy ? null : _addCategory),
            ],
          ),
          if (withDelete) ...<Widget>[
            const SizedBox(height: 16),
            saveButton,
            const SizedBox(height: 8),
            MoneySheetDeleteLink(
              label: 'Delete',
              onTap: _busy ? null : _delete,
            ),
          ],
        ],
      ),
    );
  }
}
