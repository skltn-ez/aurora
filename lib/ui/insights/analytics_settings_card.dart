/// Tracking switch and clear-history confirmation card for Analytics.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../money/money_undo.dart';
import '../shared/shared.dart';

/// Card with the "Track changes" switch and "Clear history" action.
class AnalyticsSettingsCard extends ConsumerWidget {
  const AnalyticsSettingsCard({
    super.key,
    required this.tracking,
    required this.hasHistory,
  });

  final bool tracking;
  final bool hasHistory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Track changes',
                        style: auroraSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tasks, habits, food, money, memory and settings',
                        style: theme.text.body15.copyWith(color: c.mute2),
                      ),
                    ],
                  ),
                ),
                AuroraSwitch(
                  value: tracking,
                  semanticLabel: 'Track changes',
                  onChanged: (bool v) => _setTracking(context, ref, v),
                ),
              ],
            ),
          ),
          if (hasHistory)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Clear history',
                          style: auroraSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Your tasks and data stay',
                          style: theme.text.body15.copyWith(color: c.mute2),
                        ),
                      ],
                    ),
                  ),
                  AuroraPillButton(
                    label: 'Clear',
                    kind: AuroraPillButtonKind.danger,
                    minHeight: 44,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 4,
                    ),
                    textStyle: theme.text.button15,
                    semanticLabel: 'Clear history',
                    onPressed: () => _confirmClear(context, ref),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _setTracking(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    final bool laptop = LaptopLayout.of(context);
    try {
      await ref
          .read(settingsRepositoryProvider)
          .setBool(SettingKeys.trackChanges, value);
    } catch (_) {
      if (messenger != null) {
        showMoneyToast(
          messenger,
          "Couldn't save that. Try again.",
          laptop: laptop,
        );
      }
    }
  }

  void _confirmClear(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    showAuroraBottomSheet<void>(
      context: context,
      semanticLabel: 'Clear history',
      builder: (BuildContext sheetContext) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'Clear history?',
              style: theme.text.title18.copyWith(color: c.ink),
            ),
            const SizedBox(height: 6),
            Text(
              'Your tasks and data stay. This only removes the change '
              'history, and it cannot be undone.',
              style: theme.text.body15.copyWith(color: c.mute),
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: AuroraPillButton(
                    label: 'Keep it',
                    kind: AuroraPillButtonKind.soft,
                    onPressed: () => Navigator.of(sheetContext).maybePop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AuroraPillButton(
                    label: 'Clear history',
                    kind: AuroraPillButtonKind.danger,
                    onPressed: () {
                      Navigator.of(sheetContext).maybePop();
                      _clearHistory(context, ref);
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _clearHistory(BuildContext context, WidgetRef ref) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    final bool laptop = LaptopLayout.of(context);
    try {
      await ref.read(historyRepositoryProvider).clearHistory();
      if (messenger != null) {
        showMoneyToast(messenger, 'History cleared', laptop: laptop);
      }
    } catch (_) {
      if (messenger != null) {
        showMoneyToast(
          messenger,
          "Couldn't clear history. Try again.",
          laptop: laptop,
        );
      }
    }
  }
}
