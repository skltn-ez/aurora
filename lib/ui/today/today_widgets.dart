/// Building blocks for the Today page: section headers, the suggestion
/// banner and the food/money summary cards. Rows live in `task_rows.dart`.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'today_format.dart';

/// `Title` plus an optional link-style action, as on Today and Agenda cards.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.actionSemanticLabel,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? actionSemanticLabel;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(title, style: theme.text.title18.copyWith(color: c.ink)),
        ),
        if (actionLabel != null)
          AuroraPressable(
            onTap: onAction,
            semanticLabel: actionSemanticLabel ?? actionLabel,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    actionLabel!,
                    style: theme.text.button15.copyWith(color: c.link),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A quiet suggestion card: title and body on the calm pill, with a primary
/// action and a dismiss button.
class SuggestionBanner extends StatelessWidget {
  const SuggestionBanner({
    super.key,
    required this.title,
    this.body = '',
    required this.actionLabel,
    required this.onAction,
    required this.dismissLabel,
    required this.onDismiss,
  });

  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String dismissLabel;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Semantics(
      container: true,
      label: 'Suggestion',
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        decoration: BoxDecoration(
          color: c.calmPill,
          borderRadius: BorderRadius.circular(theme.radii.r28),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.text.body15Semi.copyWith(
                      color: c.calmOnPill,
                      height: 1.25,
                    ),
                  ),
                  if (body.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        body,
                        style: theme.text.body14.copyWith(color: c.calmOnMute),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            if (onAction != null && actionLabel != null)
              AuroraPressable(
                onTap: onAction,
                semanticLabel: actionLabel,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.calmOnPill,
                        borderRadius: BorderRadius.circular(theme.radii.r22),
                      ),
                      child: Text(
                        actionLabel!,
                        style: theme.text.button15.copyWith(color: c.calmPill),
                      ),
                    ),
                  ),
                ),
              ),
            AuroraIconButton(
              icon: Icon(Icons.close, size: 18, color: c.calmOnPill),
              semanticLabel: dismissLabel,
              onPressed: onDismiss,
              backgroundColor: c.calmPill2,
              foregroundColor: c.calmOnPill,
              iconSize: 18,
              visualSize: 44,
            ),
          ],
        ),
      ),
    );
  }
}

/// The two mini stat cards: calories left today and money left this month.
/// Money values are integer minor units.
class DaySummaryCards extends StatelessWidget {
  const DaySummaryCards({
    super.key,
    required this.kcalLeft,
    required this.kcalEaten,
    required this.kcalGoal,
    required this.moneyLeftMinor,
    required this.moneySpentMinor,
    required this.moneyBudgetMinor,
    required this.currency,
    this.onOpenFood,
    this.onOpenMoney,
  });

  final double kcalLeft;
  final double kcalEaten;
  final double kcalGoal;
  final int moneyLeftMinor;
  final int moneySpentMinor;
  final int moneyBudgetMinor;
  final String currency;
  final VoidCallback? onOpenFood;
  final VoidCallback? onOpenMoney;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final double eatenPct = kcalGoal <= 0
        ? 0
        : (kcalEaten / kcalGoal * 100).clamp(0, 100);
    final double spentPct = moneyBudgetMinor <= 0
        ? 0
        : (moneySpentMinor / moneyBudgetMinor * 100).clamp(0, 100);
    final bool overBudget = moneyLeftMinor < 0;

    Widget card({
      required String top,
      required String sub,
      required double pct,
      required Color fill,
      required String semanticLabel,
      VoidCallback? onTap,
    }) {
      return Expanded(
        child: AuroraPressable(
          onTap: onTap,
          semanticLabel: semanticLabel,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(theme.radii.r24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '$top left',
                  style: theme.text.body15Semi.copyWith(color: c.ink),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 12),
                  child: Text(
                    sub,
                    style: theme.text.body15.copyWith(color: c.mute2),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // Keeps both bars on one line when only one card wraps.
                const Spacer(),
                const SizedBox(height: 12),
                // The fixed height lets the row measure both cards: the bar itself
                // cannot answer how high it wants to be.
                SizedBox(
                  height: 12,
                  child: AuroraProgressBar(
                    value: pct / 100,
                    height: 12,
                    color: fill,
                    semanticLabel: '$top progress',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          card(
            top: '${kcalText(kcalLeft)} kcal',
            sub: '${kcalText(kcalEaten)} eaten',
            pct: eatenPct,
            fill: c.orange,
            semanticLabel: 'Food today',
            onTap: onOpenFood,
          ),
          const SizedBox(width: 10),
          card(
            top: moneyText(moneyLeftMinor, currency: currency),
            sub: '${moneyText(moneySpentMinor, currency: currency)} spent',
            pct: spentPct,
            fill: overBudget ? c.red : c.lime,
            semanticLabel: 'Money this month',
            onTap: onOpenMoney,
          ),
        ],
      ),
    );
  }
}
