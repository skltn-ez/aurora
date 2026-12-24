/// The Wishlist page in Money: what is saved, what each plan needs, the
/// wishes still to buy, and the bought ones.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../shared/shared.dart';
import 'money_format.dart';
import 'money_providers.dart';
import 'money_undo.dart';
import 'wish_form_sheet.dart';
import 'wish_providers.dart';
import 'wish_sheet.dart';

/// The Wishlist page. Pushed over Money, with its own back and bottom button.
class WishlistPage extends ConsumerWidget {
  const WishlistPage({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AsyncValue<WishlistData> list = ref.watch(wishlistProvider);

    ref.listen<AsyncValue<WishlistData>>(wishlistProvider, (
      AsyncValue<WishlistData>? _,
      AsyncValue<WishlistData> next,
    ) {
      if (next.hasError) {
        final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
          context,
        );
        if (messenger != null) {
          showMoneyToast(
            messenger,
            "Couldn't load your wishlist. Try again.",
            laptop: LaptopLayout.of(context),
          );
        }
      }
    });

    if (LaptopLayout.of(context)) {
      return Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 24, 20, 18),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: AuroraScriptTitle(
                    'Wishlist',
                    style: theme.text.script34,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (list) {
              AsyncValue<WishlistData>(hasError: true) => AuroraLaptopScroll(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                sections: <AuroraColumnSection>[
                  AuroraColumnSection(
                    AuroraEmptyState(
                      title: "Couldn't load your wishlist",
                      message: 'Nothing was changed. Try again in a moment.',
                      action: AuroraPillButton(
                        label: 'Try again',
                        kind: AuroraPillButtonKind.soft,
                        onPressed: () => ref.invalidate(wishlistProvider),
                      ),
                    ),
                  ),
                ],
              ),
              AsyncValue<WishlistData>(value: final WishlistData? data)
                  when data != null =>
                _WishlistBody(data: data),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AuroraPillButton(
                label: 'Add a wish',
                minHeight: 56,
                padding: const EdgeInsets.symmetric(horizontal: 36),
                onPressed: () => showWishFormSheet(context),
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      children: <Widget>[
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: <Widget>[
                if (onBack != null) ...<Widget>[
                  AuroraIconButton(
                    icon: Icon(Icons.chevron_left, size: 22, color: c.ink),
                    semanticLabel: 'Back to Money',
                    onPressed: onBack,
                    backgroundColor: c.card,
                    foregroundColor: c.ink,
                    iconSize: 22,
                    visualSize: 48,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: AuroraScriptTitle(
                    'Wishlist',
                    style: theme.text.script34,
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: switch (list) {
            AsyncValue<WishlistData>(hasError: true) => AuroraEmptyState(
              title: "Couldn't load your wishlist",
              message: 'Nothing was changed. Try again in a moment.',
              action: AuroraPillButton(
                label: 'Try again',
                kind: AuroraPillButtonKind.soft,
                onPressed: () => ref.invalidate(wishlistProvider),
              ),
            ),
            AsyncValue<WishlistData>(value: final WishlistData? data)
                when data != null =>
              _WishlistBody(data: data),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            28 + MediaQuery.paddingOf(context).bottom,
          ),
          child: AuroraPillButton(
            label: 'Add a wish',
            expanded: true,
            minHeight: 56,
            onPressed: () => showWishFormSheet(context),
          ),
        ),
      ],
    );
  }
}

class _WishlistBody extends ConsumerWidget {
  const _WishlistBody({required this.data});

  final WishlistData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String currency = ref.watch(currencyProvider);
    String fmt(int minor) => formatMinor(minor, currency: currency);
    final List<Widget> children = <Widget>[];

    if (data.wishes.isEmpty) {
      children.add(_EmptyWishes(onPick: _newWish));
    } else {
      children.add(_SummaryCard(data: data, fmt: fmt));
      for (final WishView view in data.active) {
        children.add(_WishCard(view: view, data: data, fmt: fmt));
      }
      if (data.bought.isNotEmpty) {
        children.add(_BoughtCard(data: data, fmt: fmt));
      }
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
          child: Text(
            "Money you set aside comes out of your monthly budget, so you "
            "have less left to spend. When you buy the wish, it isn't counted "
            "again. I only keep track; the money stays where you keep it.",
            style: AuroraTheme.of(context).text.body15
                .copyWith(color: AuroraTheme.of(context).colors.mute),
          ),
        ),
      );
    }

    if (LaptopLayout.of(context)) {
      return AuroraLaptopScroll(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        sections: <AuroraColumnSection>[
          for (final Widget child in children) AuroraColumnSection(child),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: children.length,
      separatorBuilder: (BuildContext context, int index) =>
          const SizedBox(height: 12),
      itemBuilder: (BuildContext context, int index) => children[index],
    );
  }

  void _newWish(BuildContext context, String name) {
    showWishFormSheet(context, initialName: name);
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.data, required this.fmt});

  final WishlistData data;
  final String Function(int) fmt;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final int monthIndex = int.parse(data.month.substring(5, 7)) - 1;
    final String monthName = monthNames[monthIndex];
    final int room = data.wishesRoomMinor < 0 ? 0 : data.wishesRoomMinor;
    final String head;
    final String sub;
    if (data.active.isEmpty) {
      head = 'Nothing to save for right now';
      sub = 'Add a wish and I will plan it.';
    } else if (data.over) {
      head =
          'Your wishes are ${fmt(data.monthNeedMinor - room)} a month too much';
      sub =
          'They add up to ${fmt(data.monthNeedMinor)} a month, and your budget '
          'has room for about ${fmt(room)}. Give one more time.';
    } else if (data.monthToGoMinor > 0) {
      head = '${fmt(data.monthToGoMinor)} to set aside this month';
      sub =
          '${fmt(data.savedTotalMinor)} saved in total. '
          '${fmt(data.monthNeedMinor)} a month for '
          '${data.active.length} ${data.active.length == 1 ? 'wish' : 'wishes'}. '
          'You have ${fmt(data.leftThisMonthMinor < 0 ? 0 : data.leftThisMonthMinor)} '
          "left in this month's budget.";
    } else {
      head = 'All set aside for $monthName';
      sub =
          '${fmt(data.savedTotalMinor)} saved in total. '
          '${fmt(data.monthNeedMinor)} a month for '
          '${data.active.length} ${data.active.length == 1 ? 'wish' : 'wishes'}. '
          'Nothing more to set aside this month.';
    }
    return Semantics(
      container: true,
      label: '$head. $sub',
      child: ExcludeSemantics(
        child: Container(
          decoration: BoxDecoration(
            color: data.over ? c.peach : c.card,
            borderRadius: BorderRadius.circular(theme.radii.r28),
          ),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(head, style: theme.text.title21.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              Text(
                sub,
                style: theme.text.body15.copyWith(
                  color: data.over ? c.ink : c.mute,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WishCard extends ConsumerWidget {
  const _WishCard({required this.view, required this.data, required this.fmt});

  final WishView view;
  final WishlistData data;
  final String Function(int) fmt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final WishPlan plan = view.plan;
    final int price = view.wish.priceMinor;
    final int percent = price <= 0
        ? 0
        : ((plan.savedMinor * 100) ~/ price).clamp(0, 100);
    final String planText = plan.ready
        ? 'Ready to buy'
        : '${fmt(plan.monthlyNeedMinor)} a month, ready in '
              '${wishMonthLabel(view.readyMonth)}';
    final String cta = plan.ready
        ? 'I bought it'
        : plan.toGoThisMonthMinor > 0
        ? 'Set aside'
        : 'Add more';
    void openPlan() => showWishSheet(context, view.wish.id);
    final Widget button = AuroraPillButton(
      label: cta,
      kind: plan.ready || plan.toGoThisMonthMinor > 0
          ? AuroraPillButtonKind.primary
          : AuroraPillButtonKind.soft,
      minHeight: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      textStyle: theme.text.button15,
      semanticLabel: plan.ready
          ? 'I bought ${view.wish.name}'
          : 'Set money aside for ${view.wish.name}',
      onPressed: plan.ready
          ? () async {
              await showWishBuySheet(context, view);
            }
          : openPlan,
    );
    final bool bigText = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    return AuroraCard(
      radius: theme.radii.r28,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AuroraPressable(
            onTap: openPlan,
            semanticLabel:
                '${view.wish.name}, ${fmt(plan.savedMinor)} of '
                '${fmt(price)} saved, $planText',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        view.wish.name,
                        style: theme.text.title18.copyWith(color: c.ink),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '$percent%',
                      style: theme.text.body15Semi.copyWith(color: c.ink),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${fmt(plan.savedMinor)} of ${fmt(price)}',
                  style: theme.text.body15.copyWith(color: c.mute2),
                ),
                const SizedBox(height: 10),
                AuroraProgressBar(
                  value: price <= 0 ? 0 : plan.savedMinor / price,
                  height: 12,
                  color: c.lime,
                  trackColor: c.track,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (bigText) ...<Widget>[
            Text(planText, style: theme.text.body15.copyWith(color: c.mute)),
            const SizedBox(height: 8),
            button,
          ] else
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    planText,
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                ),
                const SizedBox(width: 12),
                button,
              ],
            ),
        ],
      ),
    );
  }
}

class _BoughtCard extends ConsumerWidget {
  const _BoughtCard({required this.data, required this.fmt});

  final WishlistData data;
  final String Function(int) fmt;

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    WishView view,
  ) async {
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
    if (action == null) return;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      radius: theme.radii.r28,
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Bought', style: theme.text.title18.copyWith(color: c.ink)),
          const SizedBox(height: 4),
          for (final WishView view in data.bought)
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        view.wish.name,
                        style: theme.text.body16.copyWith(
                          color: c.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${fmt(view.wish.paidMinor ?? view.wish.priceMinor)}, '
                        '${view.wish.doneDay == null ? '' : formatRelativeDay(view.wish.doneDay!, data.today)}',
                        style: theme.text.body15.copyWith(color: c.mute2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AuroraPressable(
                  onTap: () => _remove(context, ref, view),
                  semanticLabel: 'Remove ${view.wish.name}',
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: 48,
                      minWidth: 48,
                    ),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          'Remove',
                          style: theme.text.link.copyWith(color: c.link),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _EmptyWishes extends StatelessWidget {
  const _EmptyWishes({required this.onPick});

  final void Function(BuildContext context, String name) onPick;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      radius: theme.radii.r28,
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: c.soft, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Icon(Icons.favorite_border, size: 26, color: c.mid),
          ),
          const SizedBox(height: 16),
          Text(
            'What are you saving for?',
            style: theme.text.title21.copyWith(color: c.ink),
          ),
          const SizedBox(height: 6),
          Text(
            'Add it with its price, and I will work out how much to set '
            'aside each month. Or tell me "I want a new phone for 80,000 '
            'in 8 months".',
            style: theme.text.body16.copyWith(color: c.mute),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String idea in const <String>[
                'New phone',
                'Headphones',
                'A trip',
              ])
                AuroraPressable(
                  onTap: () => onPick(context, idea),
                  semanticLabel: 'Add $idea',
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.soft,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          child: Text(
                            idea,
                            style: theme.text.button15.copyWith(color: c.ink),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
