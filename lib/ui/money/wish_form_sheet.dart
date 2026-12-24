/// The sheet for adding a wish or editing its plan. The plan is worked out
/// live from either a number of months or a monthly amount, and switching
/// between the two carries the worked-out value across.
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
import 'wish_providers.dart';

/// Opens the add sheet, or the edit sheet when [existing] is given.
Future<void> showWishFormSheet(
  BuildContext context, {
  WishView? existing,
  String? initialName,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: existing == null ? 'Add a wish' : 'Edit plan',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) =>
        _WishFormSheet(existing: existing, initialName: initialName),
  );
}

class _WishFormSheet extends ConsumerStatefulWidget {
  const _WishFormSheet({this.existing, this.initialName});

  final WishView? existing;
  final String? initialName;

  @override
  ConsumerState<_WishFormSheet> createState() => _WishFormSheetState();
}

class _WishFormSheetState extends ConsumerState<_WishFormSheet> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _price = TextEditingController();
  final TextEditingController _savedAlready = TextEditingController();
  final TextEditingController _monthly = TextEditingController();
  final TextEditingController _note = TextEditingController();

  late String _month;
  late String _by;
  int _months = 6;
  int? _room;
  int? _usual;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final WishView? existing = widget.existing;
    _month =
        existing?.month ?? ref.read(appClockProvider).today().substring(0, 7);
    _by = existing?.wish.plan ?? 'time';
    if (existing == null && widget.initialName != null) {
      _name.text = widget.initialName!;
    }
    if (existing != null) {
      _name.text = existing.wish.name;
      _price.text = majorAmountText(existing.wish.priceMinor);
      _note.text = existing.wish.note;
      _months = existing.plan.months.clamp(1, 60).toInt();
      if (existing.wish.monthlyMinor != null) {
        _monthly.text = majorAmountText(existing.wish.monthlyMinor!);
      } else if (existing.wish.plan == 'amount') {
        _monthly.text = majorAmountText(existing.plan.monthlyNeedMinor);
      }
    }
    _loadRoom();
  }

  Future<void> _loadRoom() async {
    final WishRepository repo = ref.read(wishRepositoryProvider);
    final int room = await repo.roomFor(wishId: widget.existing?.wish.id);
    final int? usual = await repo.usualSpending();
    if (!mounted) return;
    setState(() {
      _room = room;
      _usual = usual;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _savedAlready.dispose();
    _monthly.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _priceMinor {
    if (_price.text.trim().isEmpty) return null;
    final AmountResult parsed = parseAmount(_price.text);
    return parsed is AmountOk ? parsed.minor : null;
  }

  int get _savedAlreadyMinor {
    if (_savedAlready.text.trim().isEmpty) return 0;
    final AmountResult parsed = parseAmount(_savedAlready.text);
    return parsed is AmountOk ? parsed.minor : 0;
  }

  List<WishEntryValue> get _entryValues {
    if (widget.existing != null) {
      return <WishEntryValue>[
        for (final WishEntry e in widget.existing!.entries)
          WishEntryValue(
            amountMinor: e.amountMinor,
            month: e.month,
            start: e.start,
          ),
      ];
    }
    final int saved = _savedAlreadyMinor;
    return saved <= 0
        ? const <WishEntryValue>[]
        : <WishEntryValue>[
            WishEntryValue(amountMinor: saved, month: _month, start: true),
          ];
  }

  WishPlan? _planFor(int priceMinor) {
    if (_by == 'time') {
      return calculateWishPlan(
        priceMinor: priceMinor,
        plan: 'time',
        currentMonth: _month,
        targetMonth: wishAddMonths(_month, _months - 1),
        entries: _entryValues,
      );
    }
    final AmountResult parsed = parseAmount(_monthly.text);
    if (parsed is! AmountOk) return null;
    return calculateWishPlan(
      priceMinor: priceMinor,
      plan: 'amount',
      currentMonth: _month,
      monthlyMinor: parsed.minor,
      entries: _entryValues,
    );
  }

  String? _reason(int? priceMinor, WishPlan? plan) {
    if (_name.text.trim().isEmpty) return 'Name it first.';
    if (priceMinor == null) return 'Add the price.';
    if (plan == null) return 'Add a monthly amount.';
    return null;
  }

  void _switchBy(String by) {
    if (by == _by) return;
    final int? price = _priceMinor;
    final WishPlan? current = price == null ? null : _planFor(price);
    setState(() {
      if (by == 'amount' && current != null) {
        _monthly.text = majorAmountText(current.monthlyNeedMinor);
      } else if (by == 'time' && current != null) {
        _months = current.months.clamp(1, 60).toInt();
      }
      _by = by;
    });
  }

  void _fixMonths(int months) {
    setState(() {
      _by = 'time';
      _months = months.clamp(1, 60).toInt();
    });
  }

  Future<void> _pickMonth() async {
    final int? picked = await showAuroraBottomSheet<int>(
      context: context,
      semanticLabel: 'Pick a month',
      builder: (BuildContext sheetContext) {
        final AuroraTheme theme = AuroraTheme.of(sheetContext);
        final AuroraColors c = theme.colors;
        return SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Pick a month',
                      style: theme.text.title24.copyWith(color: c.ink),
                    ),
                  ),
                  AuroraIconButton(
                    icon: Icon(Icons.close, size: 18, color: c.ink),
                    semanticLabel: 'Close',
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    backgroundColor: c.soft,
                    foregroundColor: c.ink,
                    iconSize: 18,
                    visualSize: 44,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: 60,
                  itemBuilder: (BuildContext context, int index) {
                    final int months = index + 1;
                    final String key = wishAddMonths(_month, index);
                    return AuroraPressable(
                      onTap: () => Navigator.of(sheetContext).pop(months),
                      semanticLabel:
                          '${wishMonthLabel(key)}, $months '
                          '${months == 1 ? 'month' : 'months'}',
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                wishMonthLabel(key),
                                style: theme.text.body16.copyWith(color: c.ink),
                              ),
                            ),
                            Text(
                              '$months ${months == 1 ? 'month' : 'months'}',
                              style: theme.text.body15.copyWith(color: c.mute),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _months = picked.clamp(1, 60).toInt());
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final int? price = _priceMinor;
    final WishPlan? plan = price == null ? null : _planFor(price);
    final String? reason = _reason(price, plan);
    if (reason != null || price == null || plan == null) {
      setState(() {});
      return;
    }
    setState(() => _busy = true);
    final String name = _name.text.trim();
    final String note = _note.text.trim();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final WishRepository repo = ref.read(wishRepositoryProvider);
    final WishView? existing = widget.existing;
    final String? targetMonth = _by == 'time'
        ? wishAddMonths(_month, _months - 1)
        : null;
    int? monthlyMinor;
    if (_by == 'amount') {
      final AmountResult parsed = parseAmount(_monthly.text);
      if (parsed is AmountOk) monthlyMinor = parsed.minor;
    }

    final UndoableAction? action = await trackedWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () => existing == null
          ? repo
                .addWish(
                  name: name,
                  priceMinor: price,
                  plan: _by,
                  targetMonth: targetMonth,
                  monthlyMinor: monthlyMinor,
                  note: note,
                  savedAlreadyMinor: _savedAlreadyMinor,
                )
                .then((_) {})
          : repo.editWish(
              existing.wish.id,
              name: name,
              priceMinor: price,
              plan: _by,
              targetMonth: targetMonth,
              monthlyMinor: monthlyMinor,
              note: note,
            ),
      message: existing == null
          ? '$name added to your wishlist'
          : '$name updated',
      failureMessage: "Couldn't save that wish. Try again.",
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
    final WishView? existing = widget.existing;
    final int? price = _priceMinor;
    final WishPlan? plan = price == null ? null : _planFor(price);
    final int? room = _room;
    final bool over =
        plan != null &&
        !plan.ready &&
        room != null &&
        plan.monthlyNeedMinor > room;
    final int? fits = over && room > 0
        ? smallestMonthsToFit(plan.startOfMonthLeftMinor, room)
        : null;
    final bool canFix = fits != null && fits > 0 && fits <= 60;
    final String? reason = _reason(price, plan);
    final String untilMonth = wishAddMonths(_month, _months - 1);
    final String readyMonth = plan == null
        ? untilMonth
        : plan.monthlyNeedMinor <= 0
        ? untilMonth
        : wishAddMonths(_month, plan.months - 1);

    String planText = '';
    String fitText = '';
    if (plan != null) {
      if (plan.ready) {
        planText = 'You already have enough for this.';
      } else {
        planText =
            'Set aside ${formatMinor(plan.monthlyNeedMinor, currency: currency)} '
            'a month and you can buy it in ${wishMonthLabel(readyMonth)}.';
      }
      if (!plan.ready && room != null) {
        if (over) {
          fitText = room > 0
              ? 'Your monthly budget has room for about '
                    '${formatMinor(room, currency: currency)}, so this is '
                    '${formatMinor(plan.monthlyNeedMinor - room, currency: currency)} too much.'
              : 'Your monthly budget has no room left for another wish.';
        } else if (_usual != null) {
          final int spare = room - plan.monthlyNeedMinor;
          fitText = spare < 10000
              ? 'It fits, but only just. Your monthly budget is full after this.'
              : 'It fits. After it, your monthly budget still has about '
                    '${formatMinor(spare, currency: currency)} to spare.';
        } else {
          fitText =
              'That leaves ${formatMinor(room - plan.monthlyNeedMinor, currency: currency)} '
              "of your monthly budget for everything else. After a full month I'll know what you usually spend.";
        }
      }
    }

    final Widget saveButton = AuroraPillButton(
      label: existing == null ? 'Add to wishlist' : 'Save',
      expanded: true,
      minHeight: 56,
      onPressed: reason != null || _busy ? null : _save,
    );

    return AuroraSheetBody(
      header: MoneySheetHeader(
        title: existing == null ? 'Add a wish' : 'Edit plan',
        onClose: () => Navigator.of(context).pop(),
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          saveButton,
          if (reason != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  reason,
                  textAlign: TextAlign.center,
                  style: theme.text.body15.copyWith(color: c.mute),
                ),
              ),
            ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AuroraTextField(
            controller: _name,
            label: 'What',
            hintText: 'New phone, a trip…',
            semanticLabel: 'Wish name',
            onChanged: (_) => setState(() {}),
            style: theme.text.input17Semi,
            minHeight: 54,
          ),
          const SizedBox(height: 12),
          AuroraTextField(
            controller: _price,
            label: 'Price',
            hintText: '80,000',
            semanticLabel: 'Price',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            style: theme.text.input17Semi,
            prefix: Text(
              currency,
              style: theme.text.input17Semi.copyWith(color: c.mute),
            ),
            minHeight: 54,
          ),
          if (existing == null) ...<Widget>[
            const SizedBox(height: 12),
            AuroraTextField(
              controller: _savedAlready,
              label: 'Saved already',
              hintText: '0',
              semanticLabel: 'Saved already',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              style: theme.text.input17Semi,
              prefix: Text(
                currency,
                style: theme.text.input17Semi.copyWith(color: c.mute),
              ),
              minHeight: 54,
            ),
            Padding(
              padding: const EdgeInsets.only(left: 6, top: 6),
              child: Text(
                "This does not touch this month's budget.",
                style: theme.text.body15.copyWith(color: c.mute),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Plan it by',
            style: theme.text.body15Semi.copyWith(color: c.ink),
          ),
          const SizedBox(height: 8),
          AuroraSegmentedOptions<String>(
            options: const <AuroraSegmentedOption<String>>[
              AuroraSegmentedOption<String>(value: 'time', label: 'By time'),
              AuroraSegmentedOption<String>(
                value: 'amount',
                label: 'By amount',
              ),
            ],
            selected: _by,
            onSelected: _switchBy,
          ),
          const SizedBox(height: 10),
          if (_by == 'time')
            Row(
              children: <Widget>[
                Expanded(
                  child: AuroraPressable(
                    onTap: _pickMonth,
                    semanticLabel:
                        'Pick a month, currently ${wishMonthLabel(untilMonth)}',
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            '$_months ${_months == 1 ? 'month' : 'months'}',
                            style: theme.text.body16.copyWith(
                              color: c.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Until ${wishMonthLabel(untilMonth)}',
                            style: theme.text.body15.copyWith(color: c.mute2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                AuroraIconButton(
                  icon: Icon(Icons.remove, size: 16, color: c.ink),
                  semanticLabel: 'One month less',
                  onPressed: _months <= 1
                      ? null
                      : () => setState(() => _months -= 1),
                  backgroundColor: c.soft,
                  foregroundColor: c.ink,
                  iconSize: 16,
                  visualSize: 44,
                ),
                const SizedBox(width: 8),
                AuroraIconButton(
                  icon: Icon(Icons.add, size: 16, color: c.ink),
                  semanticLabel: 'One month more',
                  onPressed: _months >= 60
                      ? null
                      : () => setState(() => _months += 1),
                  backgroundColor: c.soft,
                  foregroundColor: c.ink,
                  iconSize: 16,
                  visualSize: 44,
                ),
              ],
            )
          else
            AuroraTextField(
              controller: _monthly,
              label: 'Each month',
              hintText: '10,000',
              semanticLabel: 'Amount each month',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              style: theme.text.input17Semi,
              prefix: Text(
                currency,
                style: theme.text.input17Semi.copyWith(color: c.mute),
              ),
              minHeight: 54,
            ),
          const SizedBox(height: 12),
          AuroraTextField(
            controller: _note,
            label: 'Link or note',
            hintText: 'Optional',
            semanticLabel: 'Link or note',
            onChanged: (_) => setState(() {}),
            style: theme.text.input17,
            maxLines: 2,
            minLines: 1,
            minHeight: 54,
          ),
          if (plan != null) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: over ? c.peach : c.blue,
                borderRadius: BorderRadius.circular(22),
              ),
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Semantics(
                    container: true,
                    liveRegion: true,
                    label: '$planText $fitText',
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            planText,
                            style: theme.text.body15Semi.copyWith(color: c.ink),
                          ),
                          if (fitText.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 4),
                            Text(
                              fitText,
                              style: theme.text.body15.copyWith(color: c.ink),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (canFix) ...<Widget>[
                    const SizedBox(height: 10),
                    AuroraPillButton(
                      label: 'Take $fits ${fits == 1 ? 'month' : 'months'}',
                      kind: AuroraPillButtonKind.soft,
                      minHeight: 48,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 6,
                      ),
                      onPressed: () => _fixMonths(fits),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
