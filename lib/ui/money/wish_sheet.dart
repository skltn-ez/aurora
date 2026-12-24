/// The wish sheet: set money aside or take some back, see the last entries,
/// edit the plan, record a purchase or delete the wish. A bought wish shows
/// only its result and Remove.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'money_format.dart';
import 'money_providers.dart';
import 'money_sheet_parts.dart';
import 'money_undo.dart';
import 'wish_form_sheet.dart';
import 'wish_providers.dart';

/// Opens the sheet for [wishId]. An id that no longer exists says so and
/// never crashes.
Future<void> showWishSheet(BuildContext context, String wishId) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Wish',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) =>
        _WishSheet(wishId: wishId, rootContext: context),
  );
}

class _WishSheet extends ConsumerStatefulWidget {
  const _WishSheet({required this.wishId, required this.rootContext});

  final String wishId;
  final BuildContext rootContext;

  @override
  ConsumerState<_WishSheet> createState() => _WishSheetState();
}

class _WishSheetState extends ConsumerState<_WishSheet> {
  final TextEditingController _amount = TextEditingController();
  bool _out = false;
  bool _busy = false;
  String? _prefilledFor;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int _defaultAmount(WishView view) {
    final WishPlan plan = view.plan;
    if (_out) return 0;
    if (plan.toGoThisMonthMinor > 0) return plan.toGoThisMonthMinor;
    return plan.monthlyNeedMinor < plan.leftMinor
        ? plan.monthlyNeedMinor
        : plan.leftMinor;
  }

  void _prefill(WishView view) {
    final String key = '${view.wish.id}:${view.plan.savedMinor}:$_out';
    if (_prefilledFor == key) return;
    _prefilledFor = key;
    final int value = _defaultAmount(view);
    // The button and the hint below read this amount too.
    setState(() => _amount.text = value <= 0 ? '' : majorAmountText(value));
  }

  int _parsedAmount() {
    final AmountResult parsed = parseAmount(_amount.text);
    return parsed is AmountOk ? parsed.minor : 0;
  }

  Future<void> _apply(bool out) async {
    if (_busy) return;
    final WishlistData? data = ref.read(wishlistProvider).value;
    if (data == null) return;
    final WishView? view = wishViewOf(data, widget.wishId);
    if (view == null) return;
    final int parsed = _parsedAmount();
    if (parsed <= 0) return;
    final int amount = out
        ? (parsed > view.plan.savedMinor ? view.plan.savedMinor : parsed)
        : parsed;
    if (amount <= 0) return;
    setState(() => _busy = true);
    final String currency = ref.read(currencyProvider);
    final String text = formatMinor(amount, currency: currency);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final WishRepository repo = ref.read(wishRepositoryProvider);
    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () => out
          ? repo.takeBack(view.wish.id, amount)
          : repo.setAside(view.wish.id, amount),
      message: out
          ? '$text is back in your budget'
          : '$text set aside for ${view.wish.name}',
      failureMessage: "Couldn't change that wish. Try again.",
    );
    if (!mounted) return;
    if (action == null) {
      setState(() => _busy = false);
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _delete(WishView view) async {
    if (_busy) return;
    setState(() => _busy = true);
    final String currency = ref.read(currencyProvider);
    // Money that was "saved already" never came out of a budget.
    final int back = view.entries.fold<int>(
      0,
      (int sum, WishEntry e) => e.start ? sum : sum + e.amountMinor,
    );
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final WishRepository repo = ref.read(wishRepositoryProvider);
    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () => repo.deleteWish(view.wish.id),
      message: back > 0
          ? '${view.wish.name} deleted. '
                '${formatMinor(back, currency: currency)} is back in your budget'
          : '${view.wish.name} deleted',
      failureMessage: "Couldn't delete that wish. Try again.",
    );
    if (!mounted) return;
    if (action == null) {
      setState(() => _busy = false);
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _removeBought(WishView view) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () =>
          ref.read(wishRepositoryProvider).removeBoughtWish(view.wish.id),
      message: '${view.wish.name} removed',
      failureMessage: "Couldn't remove that wish. Try again.",
    );
    if (!mounted) return;
    if (action == null) {
      setState(() => _busy = false);
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _edit(WishView view) async {
    Navigator.of(context).pop();
    await showWishFormSheet(widget.rootContext, existing: view);
  }

  Future<void> _buy(WishView view) async {
    Navigator.of(context).pop();
    await showWishBuySheet(widget.rootContext, view);
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<WishlistData> list = ref.watch(wishlistProvider);
    final WishlistData? data = list.value;
    if (data == null) {
      return AuroraSheetBody(
        header: MoneySheetHeader(
          title: 'Wish',
          onClose: () => Navigator.of(context).pop(),
        ),
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    final WishView? view = wishViewOf(data, widget.wishId);
    if (view == null) {
      return AuroraSheetBody(
        header: MoneySheetHeader(
          title: 'Wish',
          onClose: () => Navigator.of(context).pop(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            'That wish is no longer there.',
            style: AuroraTheme.of(context).text.body16
                .copyWith(color: AuroraTheme.of(context).colors.mute),
          ),
        ),
      );
    }
    if (view.done) return _buildBought(context, data, view);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _prefill(view);
    });
    return _buildActive(context, data, view);
  }

  Widget _buildBought(BuildContext context, WishlistData data, WishView view) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String currency = ref.watch(currencyProvider);
    final int paid = view.wish.paidMinor ?? view.wish.priceMinor;
    final String day = view.wish.doneDay == null
        ? ''
        : formatRelativeDay(view.wish.doneDay!, data.today);
    return AuroraSheetBody(
      header: MoneySheetHeader(
        title: view.wish.name,
        onClose: () => Navigator.of(context).pop(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            decoration: BoxDecoration(
              color: c.blue,
              borderRadius: BorderRadius.circular(22),
            ),
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Semantics(
              container: true,
              label:
                  'Bought for ${formatMinor(paid, currency: currency)} on $day',
              child: ExcludeSemantics(
                child: Text(
                  'Bought for ${formatMinor(paid, currency: currency)} on $day',
                  style: theme.text.body15Semi.copyWith(color: c.ink),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          AuroraPillButton(
            label: 'Remove',
            kind: AuroraPillButtonKind.soft,
            expanded: true,
            minHeight: 52,
            onPressed: _busy ? null : () => _removeBought(view),
          ),
        ],
      ),
    );
  }

  Widget _buildActive(BuildContext context, WishlistData data, WishView view) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String currency = ref.watch(currencyProvider);
    final int? budgetLeft = ref.watch(monthBudgetProvider).value?.leftMinor;
    final WishPlan plan = view.plan;
    final int parsed = _parsedAmount();
    final int amount = _out
        ? (parsed > plan.savedMinor ? plan.savedMinor : parsed)
        : parsed;
    final String planText = plan.ready
        ? 'You have all of it. Go get it.'
        : '${formatMinor(plan.leftMinor, currency: currency)} to go. '
              '${formatMinor(plan.monthlyNeedMinor, currency: currency)} a month, '
              'ready in ${wishMonthLabel(view.readyMonth)}.';

    String hint;
    if (_out) {
      hint =
          'You can take back up to ${formatMinor(plan.savedMinor, currency: currency)}. '
          "It goes back into this month's budget.";
      if (amount > 0 && budgetLeft != null) {
        final int after = budgetLeft + amount;
        hint = after < 0
            ? "$hint You'd still be ${formatMinor(-after, currency: currency)} over."
            : "$hint You'd have ${formatMinor(after, currency: currency)} left in this month's budget.";
      }
    } else if (budgetLeft != null) {
      final int after = budgetLeft - amount;
      if (amount > 0 && after < 0) {
        hint =
            "This puts this month's budget "
            '${formatMinor(-after, currency: currency)} over. You can still set it aside.';
      } else if (amount > 0) {
        final String track = plan.toGoThisMonthMinor > 0
            ? '${formatMinor(plan.toGoThisMonthMinor, currency: currency)} this month keeps you on track. '
            : '';
        hint =
            "$track"
            "You'd have ${formatMinor(after, currency: currency)} left in this month's budget.";
      } else {
        hint = "Enter an amount to set aside from this month's budget.";
      }
    } else {
      hint = "Enter an amount to set aside from this month's budget.";
    }

    // The repository gives them oldest first.
    final List<WishEntry> lastFour = view.entries.reversed.take(4).toList();

    final bool bigText = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final Widget edit = AuroraPillButton(
      label: 'Edit plan',
      kind: AuroraPillButtonKind.soft,
      expanded: true,
      minHeight: 50,
      onPressed: _busy ? null : () => _edit(view),
    );
    final Widget buy = AuroraPillButton(
      label: 'I bought it',
      expanded: true,
      minHeight: 50,
      onPressed: _busy ? null : () => _buy(view),
    );

    return AuroraSheetBody(
      header: MoneySheetHeader(
        title: view.wish.name,
        onClose: () => Navigator.of(context).pop(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            container: true,
            label:
                '${formatMinor(plan.savedMinor, currency: currency)} saved of '
                '${formatMinor(view.wish.priceMinor, currency: currency)}. $planText',
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text.rich(
                    TextSpan(
                      children: <InlineSpan>[
                        TextSpan(
                          text: formatMinor(
                            plan.savedMinor,
                            currency: currency,
                          ),
                          style: theme.text.title21.copyWith(color: c.ink),
                        ),
                        TextSpan(
                          text:
                              ' of ${formatMinor(view.wish.priceMinor, currency: currency)}',
                          style: theme.text.body15.copyWith(color: c.mute),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  AuroraProgressBar(
                    value: view.wish.priceMinor <= 0
                        ? 0
                        : plan.savedMinor / view.wish.priceMinor,
                    height: 14,
                    color: c.lime,
                    trackColor: c.track,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    planText,
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                ],
              ),
            ),
          ),
          if (view.wish.note.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              view.wish.note,
              style: theme.text.body15.copyWith(color: c.ink),
            ),
          ],
          const SizedBox(height: 16),
          AuroraSegmentedOptions<bool>(
            options: const <AuroraSegmentedOption<bool>>[
              AuroraSegmentedOption<bool>(value: false, label: 'Set aside'),
              AuroraSegmentedOption<bool>(value: true, label: 'Take back'),
            ],
            selected: _out,
            onSelected: (bool out) {
              if (out == _out) return;
              setState(() {
                _out = out;
                _prefilledFor = null;
              });
            },
          ),
          const SizedBox(height: 10),
          AuroraTextField(
            controller: _amount,
            hintText: '0',
            semanticLabel: _out ? 'Amount to take back' : 'Amount to set aside',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            style: theme.text.input17Semi,
            prefix: Text(
              currency,
              style: theme.text.input17Semi.copyWith(color: c.mute),
            ),
            minHeight: 52,
          ),
          const SizedBox(height: 10),
          AuroraPillButton(
            label: _out ? 'Take back' : 'Set aside',
            expanded: true,
            minHeight: 52,
            onPressed: _busy || amount <= 0 ? null : () => _apply(_out),
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(hint, style: theme.text.body15.copyWith(color: c.mute)),
          ),
          if (lastFour.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            Text(
              'So far',
              style: theme.text.body15Semi.copyWith(color: c.mute),
            ),
            const SizedBox(height: 4),
            for (final WishEntry entry in lastFour)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        formatRelativeDay(entry.day, data.today),
                        style: theme.text.body15.copyWith(color: c.ink),
                      ),
                    ),
                    Text(
                      '${entry.amountMinor < 0 ? '-' : ''}'
                      '${formatMinor(entry.amountMinor.abs(), currency: currency)}',
                      style: theme.text.body15Semi.copyWith(color: c.ink),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 16),
          if (bigText) ...<Widget>[edit, const SizedBox(height: 8), buy] else
            Row(
              children: <Widget>[
                Expanded(child: edit),
                const SizedBox(width: 8),
                Expanded(child: buy),
              ],
            ),
          const SizedBox(height: 8),
          MoneySheetDeleteLink(
            label: 'Delete',
            semanticLabel: 'Delete ${view.wish.name}',
            onTap: _busy ? null : () => _delete(view),
          ),
        ],
      ),
    );
  }
}

/// Asks what was paid and what the savings cover. Returns true when the wish
/// was marked bought.
Future<bool> showWishBuySheet(BuildContext context, WishView view) async {
  final bool? result = await showAuroraBottomSheet<bool>(
    context: context,
    semanticLabel: 'I bought it',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) => _WishBuySheet(view: view),
  );
  return result ?? false;
}

class _WishBuySheet extends ConsumerStatefulWidget {
  const _WishBuySheet({required this.view});

  final WishView view;

  @override
  ConsumerState<_WishBuySheet> createState() => _WishBuySheetState();
}

class _WishBuySheetState extends ConsumerState<_WishBuySheet> {
  late final TextEditingController _paid = TextEditingController(
    text: majorAmountText(widget.view.wish.priceMinor),
  );
  bool _busy = false;

  @override
  void dispose() {
    _paid.dispose();
    super.dispose();
  }

  int? get _paidMinor {
    if (_paid.text.trim().isEmpty) return null;
    final AmountResult parsed = parseAmount(_paid.text);
    return parsed is AmountOk ? parsed.minor : null;
  }

  String _note(int? paid) {
    final String currency = ref.read(currencyProvider);
    if (paid == null) return 'Put in the price you paid.';
    final int saved = widget.view.plan.savedMinor;
    final int more = paid - saved;
    final StringBuffer text = StringBuffer();
    if (saved > 0) {
      final int used = paid < saved ? paid : saved;
      text.write(
        '${formatMinor(used, currency: currency)} comes from what you saved. '
        'It already came out of your budget, so it is not counted again. ',
      );
    }
    if (more > 0) {
      text.write(
        saved > 0
            ? 'The other ${formatMinor(more, currency: currency)} is an expense this month, under Fun.'
            : 'You had nothing saved, so all ${formatMinor(more, currency: currency)} is an expense this month, under Fun.',
      );
    } else if (more < 0) {
      text.write(
        'The ${formatMinor(-more, currency: currency)} you did not need goes back into this month\'s budget.',
      );
    }
    return text.toString().trim();
  }

  Future<void> _save() async {
    if (_busy) return;
    final int? paid = _paidMinor;
    if (paid == null) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () =>
          ref.read(wishRepositoryProvider).buyWish(widget.view.wish.id, paid),
      message: '${widget.view.wish.name} bought. Enjoy it!',
      failureMessage: "Couldn't mark that bought. Try again.",
    );
    if (!mounted) return;
    if (action == null) {
      setState(() => _busy = false);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String currency = ref.watch(currencyProvider);
    final int? paid = _paidMinor;
    final String note = _note(paid);
    return AuroraSheetBody(
      header: MoneySheetHeader(
        title: 'You bought it',
        onClose: () => Navigator.of(context).pop(false),
      ),
      footer: AuroraPillButton(
        label: paid == null ? 'Add what you paid' : 'Done',
        expanded: true,
        minHeight: 56,
        onPressed: paid == null || _busy ? null : _save,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AuroraTextField(
            controller: _paid,
            label: 'You paid',
            hintText: '0',
            semanticLabel: 'Amount you paid',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            style: theme.text.input17Semi,
            prefix: Text(
              currency,
              style: theme.text.input17Semi.copyWith(color: c.mute),
            ),
            minHeight: 54,
          ),
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: Container(
              decoration: BoxDecoration(
                color: c.blue,
                borderRadius: BorderRadius.circular(22),
              ),
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Text(
                note,
                style: theme.text.body15.copyWith(color: c.ink),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
      ),
    );
  }
}
