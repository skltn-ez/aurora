/// The list cards on the Money page: bills to pay, recent spending and
/// income, and the tip.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../shared/shared.dart';
import 'money_format.dart';

/// Shared text rules for due dates and spending rows.
String dueLabel(String dueDay, String today) {
  if (dueDay == today) return 'today';
  if (dueDay == addDays(today, 1)) return 'tomorrow';
  return formatRelativeDay(dueDay, today);
}

/// Unpaid bills, each with Mark paid.
class BillsCard extends StatelessWidget {
  const BillsCard({
    super.key,
    required this.bills,
    required this.currency,
    required this.today,
    required this.onPay,
  });

  final List<Bill> bills;
  final String currency;
  final String today;
  final ValueChanged<Bill> onPay;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      radius: theme.radii.r28,
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Bills to pay',
            style: theme.text.title18.copyWith(color: c.ink),
          ),
          for (final Bill bill in bills)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: _BillRow(
                bill: bill,
                currency: currency,
                today: today,
                onPay: onPay,
              ),
            ),
        ],
      ),
    );
  }
}

/// One bill: title and due line beside Mark paid. At large text sizes the
/// button drops under the text so neither is squeezed.
class _BillRow extends StatelessWidget {
  const _BillRow({
    required this.bill,
    required this.currency,
    required this.today,
    required this.onPay,
  });

  final Bill bill;
  final String currency;
  final String today;
  final ValueChanged<Bill> onPay;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Widget texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          bill.title,
          style: theme.text.body16.copyWith(
            color: c.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          '${formatMinor(bill.amountMinor, currency: currency)}, '
          'due ${dueLabel(bill.dueDay, today)}',
          style: theme.text.body15.copyWith(color: c.mute2),
        ),
      ],
    );
    final Widget pay = AuroraPillButton(
      label: 'Mark paid',
      kind: AuroraPillButtonKind.soft,
      minHeight: 48,
      semanticLabel: 'Mark paid: ${bill.title}',
      onPressed: () => onPay(bill),
    );
    // body15 at 2x no longer fits beside the button on a phone.
    final bool largeText = MediaQuery.textScalerOf(context).scale(15) > 24;
    if (largeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[texts, const SizedBox(height: 8), pay],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: texts),
        const SizedBox(width: 8),
        pay,
      ],
    );
  }
}

/// Recent spending and income for the month, newest first.
class LatestCard extends StatelessWidget {
  const LatestCard({
    super.key,
    required this.transactions,
    required this.categoryNames,
    required this.currency,
    required this.today,
    required this.onOpen,
  });

  final List<MoneyTransaction> transactions;
  final Map<String, String> categoryNames;
  final String currency;
  final String today;
  final ValueChanged<MoneyTransaction> onOpen;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<MoneyTransaction> shown = transactions.take(20).toList();
    return AuroraCard(
      radius: theme.radii.r28,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Latest', style: theme.text.title18.copyWith(color: c.ink)),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 6, 0, 12),
              child: Text(
                'Nothing yet. Try saying "spent 450 on lunch".',
                style: theme.text.body16.copyWith(color: c.mute),
              ),
            ),
          for (final MoneyTransaction tx in shown)
            _TransactionRow(
              tx: tx,
              categoryName: categoryNames[tx.categoryId],
              currency: currency,
              today: today,
              onTap: () => onOpen(tx),
            ),
        ],
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({
    required this.tx,
    required this.categoryName,
    required this.currency,
    required this.today,
    required this.onTap,
  });

  final MoneyTransaction tx;
  final String? categoryName;
  final String currency;
  final String today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool income = tx.kind == 'income';
    final String fallback = income ? 'Income' : 'Spending';
    final String title = tx.note.isEmpty ? (categoryName ?? fallback) : tx.note;
    final String amount = formatMinor(tx.amountMinor, currency: currency);
    // The design writes the day lowercase after Today/Yesterday/Tomorrow.
    String day = formatRelativeDay(tx.day, today);
    if (day.startsWith('T') || day.startsWith('Y')) {
      day = day[0].toLowerCase() + day.substring(1);
    }
    final String sub =
        '${tx.note.isEmpty ? '' : '${categoryName ?? fallback}, '}$day';
    final Widget texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: theme.text.body16.copyWith(
            color: c.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(sub, style: theme.text.body15.copyWith(color: c.mute2)),
      ],
    );
    // The design keeps the amount on one line at the row's right edge. A bare
    // Text would wrap at 360 px or with a big text scale, so its width is
    // measured here and the title gives way first.
    final TextStyle amountStyle = theme.text.body16.copyWith(
      color: income ? c.gtext : c.ink,
      fontWeight: FontWeight.w600,
    );
    final String amountText = income ? '+$amount' : amount;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: '$title, ${income ? 'income' : 'spent'} $amount, $sub',
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          alignment: Alignment.centerLeft,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              double widthOf(String text, TextStyle style) => (TextPainter(
                text: TextSpan(
                  text: text,
                  style: DefaultTextStyle.of(context).style.merge(style),
                ),
                textDirection: TextDirection.ltr,
                textScaler: MediaQuery.textScalerOf(context),
              )..layout()).width;
              double amountWidth = widthOf(amountText, amountStyle);
              if (amountWidth > constraints.maxWidth) {
                amountWidth = constraints.maxWidth;
              }
              final double titleWidth = constraints.maxWidth - 12 - amountWidth;
              // Very large text: the amount alone needs the row, so the title
              // keeps its own line and the amount drops under it, still right
              // aligned, like the category and bill rows do.
              if (titleWidth < 64) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    texts,
                    const SizedBox(height: 2),
                    SizedBox(
                      width: constraints.maxWidth,
                      child: Text(
                        amountText,
                        textAlign: TextAlign.right,
                        style: amountStyle,
                      ),
                    ),
                  ],
                );
              }
              return Row(
                children: <Widget>[
                  SizedBox(width: titleWidth, child: texts),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: amountWidth,
                    child: Text(
                      amountText,
                      textAlign: TextAlign.right,
                      style: amountStyle,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The one tip the page may show: an open money suggestion, when tips are on.
class MoneyTipCard extends StatelessWidget {
  const MoneyTipCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        color: theme.colors.blue,
        borderRadius: BorderRadius.circular(theme.radii.r24),
      ),
      child: Text(
        text,
        style: theme.text.body16.copyWith(color: theme.colors.ink),
      ),
    );
  }
}
