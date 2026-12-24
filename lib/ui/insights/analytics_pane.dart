/// The Analytics pane (the Settings "log" pane in the design): 7-day change
/// totals, per-kind bars, the filterable change history with per-row Undo,
/// and the tracking switch with clear-history.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../money/money_undo.dart';
import '../shared/shared.dart';
import 'analytics_history_slivers.dart';
import 'analytics_settings_card.dart';
import 'analytics_summary_cards.dart';
import 'insights_providers.dart';

export 'analytics_summary_cards.dart' show analyticsKindOrder;

/// The Analytics pane. [onBack] returns to the Settings root.
class AnalyticsPane extends ConsumerStatefulWidget {
  const AnalyticsPane({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<AnalyticsPane> createState() => _AnalyticsPaneState();
}

class _AnalyticsPaneState extends ConsumerState<AnalyticsPane> {
  /// The history kind filter; null shows everything ("All").
  String? _kind;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AsyncValue<AnalyticsSummary> summary = ref.watch(
      analyticsSummaryProvider,
    );
    final AsyncValue<List<ChangeEntry>> history = ref.watch(
      analyticsHistoryProvider(_kind),
    );
    final bool hasHistory =
        (ref.watch(analyticsHistoryProvider(null)).value ??
                const <ChangeEntry>[])
            .isNotEmpty;
    final bool tracking = ref.watch(analyticsTrackingProvider);
    final AppClock ctx = ref.watch(appClockProvider);

    ref.listen<AsyncValue<AnalyticsSummary>>(analyticsSummaryProvider, (
      _,
      AsyncValue<AnalyticsSummary> next,
    ) {
      if (!next.hasError) return;
      final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
        context,
      );
      if (messenger != null) {
        showMoneyToast(
          messenger,
          "Couldn't load analytics. Try again.",
          laptop: LaptopLayout.of(context),
        );
      }
    });

    // This page is also the Settings log pane, opened inside Settings without
    // its SafeArea, so the header keeps clear of the phone's status bar here.
    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          _header(context),
          Expanded(
            // Slivers, not a ListView of cards: the history rows are built
            // lazily, so a log with thousands of entries scrolls smoothly.
            child: CustomScrollView(
              slivers: <Widget>[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  sliver: SliverMainAxisGroup(
                    slivers: <Widget>[
                      if (summary.hasError)
                        SliverToBoxAdapter(
                          child: AuroraEmptyState(
                            title: "Couldn't load analytics",
                            message:
                                'Nothing was changed. Try again in a moment.',
                            action: AuroraPillButton(
                              label: 'Try again',
                              kind: AuroraPillButtonKind.soft,
                              onPressed: () =>
                                  ref.invalidate(analyticsSummaryProvider),
                            ),
                          ),
                        )
                      else if (!summary.hasValue)
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 48),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        )
                      else ...<Widget>[
                        SliverToBoxAdapter(
                          child: AnalyticsSummaryCard(
                            summary: summary.requireValue,
                            today: ctx.today(),
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 14)),
                        SliverToBoxAdapter(
                          child: AnalyticsKindsCard(
                            summary: summary.requireValue,
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 14)),
                        ...analyticsHistorySlivers(
                          context: context,
                          history: history,
                          anyHistory: hasHistory,
                          selectedKind: _kind,
                          onKindSelected: (String? k) =>
                              setState(() => _kind = k),
                          clock: ctx,
                          onUndo: _undo,
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 14)),
                        SliverToBoxAdapter(
                          child: AnalyticsSettingsCard(
                            tracking: tracking,
                            hasHistory: hasHistory,
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 14)),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              tracking
                                  ? 'What you type into key boxes is never '
                                        'written down.'
                                  : 'Tracking is off, so new changes are not '
                                        'written down.',
                              style: theme.text.body15.copyWith(color: c.mute),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: <Widget>[
          AuroraIconButton(
            icon: Icon(Icons.arrow_back, size: 22, color: c.ink),
            semanticLabel: 'Back',
            onPressed: widget.onBack,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Analytics',
                style: theme.text.script34.copyWith(color: c.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _undo(ChangeEntry e) {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    if (messenger == null) return;
    final bool laptop = LaptopLayout.of(context);
    undoChange(ref.read(historyRepositoryProvider), e.id)
        .then((String? refusal) {
          showMoneyToast(messenger, refusal ?? 'Undone', laptop: laptop);
        })
        .catchError((Object _) {
          showMoneyToast(
            messenger,
            "Couldn't undo that. Try again.",
            laptop: laptop,
          );
        });
  }
}
