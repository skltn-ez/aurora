/// The top cards on the Money page: the month summary and spending by
/// category against its limits. Bills, Latest and the tip live in
/// money_lists.dart.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';
import 'money_format.dart';

/// Opens the month card: what is left, the per-day amount, and the bar.
class MoneySummaryCard extends StatelessWidget {
  const MoneySummaryCard({
    super.key,
    required this.budget,
    required this.incomeMinor,
    required this.currency,
    required this.today,
    required this.onAddExpense,
    required this.onScanReceipt,
    required this.onOpenWishlist,
  });

  final MonthBudget budget;
  final int incomeMinor;
  final String currency;
  final String today;
  final VoidCallback onAddExpense;
  final VoidCallback? onScanReceipt;
  final VoidCallback onOpenWishlist;

  String _fmt(int minor) => formatMinor(minor, currency: currency);

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool laptop = LaptopLayout.of(context);
    final int left = budget.leftMinor;
    final bool over = left < 0;
    final String headline = over
        ? '${_fmt(-left)} over budget'
        : '${_fmt(left)} left';
    final String sub = budget.budgetMinor == 0
        ? 'Set a monthly limit on a category to see what is left.'
        : left > 0
        ? 'About ${formatWhole(budget.perDayMinor, currency: currency)} a day until ${endOfMonthLabel(today)}'
        : 'Your budget is ${_fmt(budget.budgetMinor)} a month';
    final int aside = budget.asideMinor;
    final bool hasAside = aside != 0;
    final bool savedPositive = aside > 0;
    final int budgetMinor = budget.budgetMinor;
    final double spentFraction = budgetMinor <= 0
        ? 0
        : (budget.spentMinor / budgetMinor).clamp(0.0, 1.0).toDouble();
    final double savedFraction = budgetMinor <= 0 || aside <= 0
        ? 0
        : (aside / budgetMinor).clamp(0.0, 1.0 - spentFraction).toDouble();
    final TextStyle labelStyle = theme.text.body15.copyWith(color: c.mute);
    final TextStyle amountStyle = labelStyle.copyWith(
      color: c.ink,
      fontWeight: FontWeight.w600,
    );

    Widget legendRow({
      required String label,
      required String amount,
      Color? dot,
      VoidCallback? onTap,
    }) {
      final Widget content = Text.rich(
        TextSpan(
          style: labelStyle,
          children: <InlineSpan>[
            TextSpan(text: '$label '),
            TextSpan(text: amount, style: amountStyle),
          ],
        ),
        maxLines: 1,
        softWrap: false,
      );
      final Widget row = Row(
        children: <Widget>[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: dot ?? const Color(0x00000000),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          if (onTap == null)
            Expanded(child: content)
          else
            // The amount stays beside its label like the other rows, and moves
            // under it as a whole when the text is large.
            Expanded(
              child: Wrap(
                spacing: 4,
                children: <Widget>[
                  Text(label, style: labelStyle),
                  Text(amount, maxLines: 1, style: amountStyle),
                ],
              ),
            ),
        ],
      );
      if (onTap == null) {
        return Semantics(
          container: true,
          label: '$label $amount',
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 30),
              child: Align(alignment: Alignment.centerLeft, child: row),
            ),
          ),
        );
      }
      return AuroraPressable(
        onTap: onTap,
        semanticLabel: '$label $amount. Open wishlist',
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(alignment: Alignment.centerLeft, child: row),
        ),
      );
    }

    return AuroraCard(
      radius: theme.radii.r28,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            container: true,
            label: '$headline. $sub',
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    headline,
                    style: theme.text.stat26.copyWith(
                      color: over ? c.red : c.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(sub, style: theme.text.body16.copyWith(color: c.mute)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Semantics(
            label:
                'Budget bar. Spent ${_fmt(budget.spentMinor)}'
                '${hasAside ? ', ${savedPositive ? 'saved for wishes' : 'taken back from wishes'} ${_fmt(aside.abs())}' : ''}.',
            child: ExcludeSemantics(
              child: SizedBox(
                height: 36,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints box) {
                      final double width = box.maxWidth.isFinite
                          ? box.maxWidth
                          : 0;
                      final double saved = width * savedFraction;
                      // A gap between the two colours, when there is room.
                      final double gap = spentFraction > 0 && saved > 4 ? 2 : 0;
                      return Row(
                        // Without this the colours have no height at all.
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (spentFraction > 0)
                            SizedBox(
                              width: width * spentFraction,
                              child: ColoredBox(color: over ? c.red : c.lime),
                            ),
                          if (savedFraction > 0) ...<Widget>[
                            SizedBox(width: gap),
                            SizedBox(
                              width: saved - gap,
                              child: ColoredBox(color: c.saved),
                            ),
                          ],
                          Expanded(child: ColoredBox(color: c.track)),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          legendRow(
            label: 'Expense',
            amount: _fmt(budget.spentMinor),
            dot: over ? c.red : c.lime,
          ),
          if (hasAside)
            legendRow(
              label: savedPositive
                  ? 'Saved for wishes'
                  : 'Taken back from wishes',
              amount: _fmt(aside.abs()),
              dot: c.saved,
              onTap: onOpenWishlist,
            ),
          legendRow(label: 'Income', amount: _fmt(incomeMinor)),
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              Expanded(
                child: AuroraPillButton(
                  label: 'Add expense',
                  minHeight: 52,
                  expanded: true,
                  onPressed: onAddExpense,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AuroraPillButton(
                  label: laptop ? 'Add a receipt' : 'Scan a receipt',
                  kind: AuroraPillButtonKind.soft,
                  minHeight: 52,
                  expanded: true,
                  onPressed: onScanReceipt,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Spending by category against each monthly limit. Tapping a row opens its
/// sheet, where the limit is changed.
class CategoriesCard extends StatelessWidget {
  const CategoriesCard({
    super.key,
    required this.categories,
    required this.currency,
    required this.onOpenCategory,
    required this.onAddCategory,
    this.asideMinor = 0,
    this.onOpenWishlist,
  });

  final List<CategorySpend> categories;
  final String currency;
  final ValueChanged<String> onOpenCategory;
  final VoidCallback onAddCategory;
  final int asideMinor;
  final VoidCallback? onOpenWishlist;

  String _fmt(int minor) => formatMinor(minor, currency: currency);

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      radius: theme.radii.r28,
      // Each category row brings 8 of its own space below.
      padding: EdgeInsets.fromLTRB(20, 8, 20, categories.isEmpty ? 20 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Where it goes',
                  style: theme.text.title18.copyWith(color: c.ink),
                ),
              ),
              AuroraPressable(
                onTap: onAddCategory,
                semanticLabel: 'Add a category',
                child: Container(
                  height: 48,
                  constraints: const BoxConstraints(minWidth: 48),
                  alignment: Alignment.centerRight,
                  child: Align(
                    widthFactor: 1,
                    child: Text(
                      'Add',
                      style: theme.text.link.copyWith(color: c.link),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (asideMinor > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 4),
              child: AuroraPressable(
                onTap: onOpenWishlist,
                semanticLabel:
                    'You saved ${_fmt(asideMinor)} for wishes, so there is '
                    'that much less to spend across these. Open wishlist',
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'You saved ${_fmt(asideMinor)} for wishes, so there is that much less to spend across these.',
                      style: theme.text.body15.copyWith(color: c.mute),
                    ),
                  ),
                ),
              ),
            ),
          if (categories.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'No categories yet. Add one to set a monthly limit.',
                style: theme.text.body15.copyWith(color: c.mute),
              ),
            ),
          if (categories.isNotEmpty) const SizedBox(height: 8),
          for (final CategorySpend row in categories)
            _CategoryRow(
              row: row,
              fmt: _fmt,
              onTap: () => onOpenCategory(row.category.id),
            ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.row,
    required this.fmt,
    required this.onTap,
  });

  final CategorySpend row;
  final String Function(int) fmt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final int? limit = row.limitMinor;
    final bool over = limit != null && row.spentMinor > limit;
    final String amount = limit == null
        ? '${fmt(row.spentMinor)} spent'
        : over
        ? 'Over by ${fmt(row.spentMinor - limit)}'
        : '${fmt(row.spentMinor)} of ${fmt(limit)}';
    final String spokenLimit = limit == null
        ? 'no limit set'
        : over
        ? 'over its limit of ${fmt(limit)}'
        : 'limit ${fmt(limit)}';
    final double fraction = limit == null || limit <= 0
        ? 0
        : row.spentMinor / limit;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel:
          '${row.category.name}, ${fmt(row.spentMinor)} spent, $spokenLimit',
      child: Padding(
        // The space between rows is part of the tap area.
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // The amount keeps its natural width and always ends at the
              // row's right edge; the name gives way first. Flex cannot size
              // one child to its content and give the rest to the other, so
              // the amount's width is measured here.
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final TextStyle nameStyle = theme.text.body16.copyWith(
                    color: c.ink,
                    fontWeight: FontWeight.w600,
                  );
                  final TextStyle amountStyle = theme.text.body15.copyWith(
                    color: over ? c.red : c.mute,
                  );
                  double widthOf(String text, TextStyle style) => (TextPainter(
                    text: TextSpan(
                      text: text,
                      style: DefaultTextStyle.of(context).style.merge(style),
                    ),
                    textDirection: TextDirection.ltr,
                    textScaler: MediaQuery.textScalerOf(context),
                  )..layout()).width;
                  var amountWidth = widthOf(amount, amountStyle);
                  if (amountWidth > constraints.maxWidth) {
                    amountWidth = constraints.maxWidth;
                  }
                  final double nameWidth =
                      constraints.maxWidth - 12 - amountWidth;
                  bool nameFits() {
                    final TextPainter painter = TextPainter(
                      text: TextSpan(
                        text: row.category.name,
                        style: DefaultTextStyle.of(context).style
                            .merge(nameStyle),
                      ),
                      textDirection: TextDirection.ltr,
                      textScaler: MediaQuery.textScalerOf(context),
                      maxLines: 2,
                    )..layout(maxWidth: nameWidth);
                    final bool fits = !painter.didExceedMaxLines;
                    painter.dispose();
                    return fits;
                  }

                  // Two lines beside the amount are not enough (large text): the
                  // name keeps its own line and the amount drops under it,
                  // still right-aligned, like the bill rows do.
                  if (nameWidth < 64 || !nameFits()) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          row.category.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: nameStyle,
                        ),
                        const SizedBox(height: 2),
                        SizedBox(
                          width: constraints.maxWidth,
                          child: Text(
                            amount,
                            maxLines: 1,
                            textAlign: TextAlign.right,
                            style: amountStyle,
                          ),
                        ),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(
                        width: nameWidth,
                        child: Text(
                          row.category.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: nameStyle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: amountWidth,
                        child: Text(
                          amount,
                          maxLines: 1,
                          textAlign: TextAlign.right,
                          style: amountStyle,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              AuroraProgressBar(
                value: fraction,
                height: 8,
                color: over ? c.red : c.lime,
                trackColor: c.track,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
