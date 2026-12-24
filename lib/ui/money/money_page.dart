/// The Money page: what is left this month, spending against limits, bills to
/// pay, and recent spending and income.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'add_money_sheet.dart';
import 'category_sheet.dart';
import 'money_format.dart';
import 'money_lists.dart';
import 'money_providers.dart';
import 'money_sections.dart';
import 'money_undo.dart';
import 'transaction_sheet.dart';

/// Money tab. Leaves room at the bottom for the dock, which the shell draws.
class MoneyPage extends ConsumerWidget {
  const MoneyPage({super.key, this.onScanReceipt, this.onOpenWishlist});

  /// Opens the receipt scanner. The page does not change tabs itself.
  final VoidCallback? onScanReceipt;

  /// Opens the Wishlist page. When null the page pushes its route itself.
  final VoidCallback? onOpenWishlist;

  void _openWishlist(BuildContext context) {
    final VoidCallback? open = onOpenWishlist;
    if (open != null) {
      open();
      return;
    }
    GoRouter.maybeOf(context)?.push('/money/wishlist');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool laptop = LaptopLayout.of(context);
    final String currency = ref.watch(currencyProvider);
    final String today =
        ref.watch(dayKeyProvider).value ?? ref.watch(appClockProvider).today();
    final AsyncValue<MonthBudget> budget = ref.watch(monthBudgetProvider);
    final AsyncValue<List<MoneyTransaction>> txs = ref.watch(
      monthTransactionsProvider,
    );
    final AsyncValue<List<Bill>> bills = ref.watch(openBillsProvider);
    final AsyncValue<List<Category>> cats = ref.watch(categoriesProvider);
    final AsyncValue<List<Suggestion>> tips = ref.watch(
      openMoneySuggestionsProvider,
    );
    final bool tipsOn = ref.watch(moneyTipsOnProvider);
    final String monthName = monthNames[int.parse(today.substring(5, 7)) - 1];

    // A failed read says so in a toast as well as in the page.
    ref.listen<AsyncValue<MonthBudget>>(monthBudgetProvider, (
      AsyncValue<MonthBudget>? _,
      AsyncValue<MonthBudget> next,
    ) {
      final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
        context,
      );
      if (next.hasError && messenger != null) {
        showMoneyToast(
          messenger,
          "Couldn't load your money. Try again.",
          laptop: LaptopLayout.of(context),
        );
      }
    });

    final List<Widget> children = <Widget>[
      Padding(
        padding: laptop
            ? const EdgeInsets.fromLTRB(6, 0, 0, 18)
            : const EdgeInsets.fromLTRB(6, 0, 0, 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  AuroraScriptTitle('Money', style: theme.text.script38),
                  const SizedBox(height: 4),
                  Text(
                    monthName,
                    style: theme.text.body16.copyWith(color: c.mute),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            AuroraIconButton(
              icon: Icon(Icons.favorite_border, size: 24, color: c.ink),
              semanticLabel: 'Wishlist',
              onPressed: () => _openWishlist(context),
              backgroundColor: c.card,
              foregroundColor: c.ink,
              iconSize: 24,
              visualSize: 48,
            ),
          ],
        ),
      ),
    ];

    if (budget.hasError) {
      children.add(
        AuroraEmptyState(
          title: "Couldn't load your money",
          message: 'Nothing was changed. Try again in a moment.',
          action: AuroraPillButton(
            label: 'Try again',
            kind: AuroraPillButtonKind.soft,
            onPressed: () => ref.invalidate(monthBudgetProvider),
          ),
        ),
      );
    } else if (!budget.hasValue) {
      children.add(const _Loading());
    } else {
      final MonthBudget b = budget.requireValue;
      final List<MoneyTransaction> month = txs.value ?? const [];
      final int income = month
          .where((MoneyTransaction t) => t.kind == 'income')
          .fold<int>(0, (int a, MoneyTransaction t) => a + t.amountMinor);
      final List<MoneyTransaction> latest = [...month]
        ..sort((MoneyTransaction a, MoneyTransaction b) {
          final int byDay = b.day.compareTo(a.day);
          return byDay != 0 ? byDay : b.createdAtUtc.compareTo(a.createdAtUtc);
        });
      final Map<String, String> names = {
        for (final Category cat in cats.value ?? const <Category>[])
          cat.id: cat.name,
      };
      final List<Suggestion> openTips = tips.value ?? const <Suggestion>[];

      children.add(
        MoneySummaryCard(
          budget: b,
          incomeMinor: income,
          currency: currency,
          today: today,
          onAddExpense: () => showAddMoneySheet(context),
          onScanReceipt: onScanReceipt,
          onOpenWishlist: () => _openWishlist(context),
        ),
      );
      if (tipsOn && openTips.isNotEmpty) {
        final Suggestion tip = openTips.first;
        children.add(
          MoneyTipCard(text: tip.body.isEmpty ? tip.title : tip.body),
        );
      }
      final List<Bill> unpaid = bills.value ?? const <Bill>[];
      if (unpaid.isNotEmpty) {
        children.add(
          BillsCard(
            bills: unpaid,
            currency: currency,
            today: today,
            onPay: (Bill bill) => _payBill(context, ref, bill),
          ),
        );
      }
      children.add(
        CategoriesCard(
          categories: b.categories,
          currency: currency,
          onOpenCategory: (String id) =>
              showCategorySheet(context, categoryId: id),
          onAddCategory: () => showCategorySheet(context),
          asideMinor: b.asideMinor,
          onOpenWishlist: () => _openWishlist(context),
        ),
      );
      children.add(
        LatestCard(
          transactions: latest,
          categoryNames: names,
          currency: currency,
          today: today,
          onOpen: (MoneyTransaction tx) => showTransactionSheet(context, tx),
        ),
      );
      if (txs.hasError) {
        children.add(
          Text(
            "Couldn't load recent spending. Try again later.",
            style: theme.text.body14.copyWith(color: c.mute),
          ),
        );
      }
    }

    if (laptop) {
      return Scaffold(
        backgroundColor: c.ground,
        body: AuroraLaptopScroll(
          sections: <AuroraColumnSection>[
            AuroraColumnSection(children.first, wide: true),
            for (int i = 1; i < children.length; i++)
              AuroraColumnSection(children[i]),
          ],
        ),
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.paddingOf(context).top + 12,
        16,
        112 + MediaQuery.paddingOf(context).bottom,
      ),
      children: <Widget>[
        for (int i = 0; i < children.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 14),
          children[i],
        ],
      ],
    );
  }

  /// Marks a bill paid. Paying writes the expense, settles the bill and
  /// completes its task in one change, so Undo reverts all three.
  Future<void> _payBill(BuildContext context, WidgetRef ref, Bill bill) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final MoneyRepository repo = ref.read(moneyRepositoryProvider);
    final String currency = ref.read(currencyProvider);
    await trackedWrite(
      messenger: messenger,
      laptop: LaptopLayout.of(context),
      history: history,
      write: () => repo.payBill(bill.id),
      message:
          '${bill.title} bill paid, '
          '${formatMinor(bill.amountMinor, currency: currency)}',
      failureMessage: "Couldn't mark ${bill.title} paid. Try again.",
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(40),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}
