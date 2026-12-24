/// Suggestion card with Yes / No actions for the Insights page.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../money/money_undo.dart';
import '../shared/shared.dart';

/// One open suggestion with Yes / No answers. No always works: it marks the
/// suggestion dismissed through [SuggestionRepository.decide], which logs
/// the change for Analytics. Yes only appears when the page was given an
/// [onAccept]; that callback owns the real action and its write.
class SuggestionCard extends ConsumerWidget {
  const SuggestionCard({super.key, required this.suggestion, this.onAccept});

  final Suggestion suggestion;
  final void Function(Suggestion suggestion)? onAccept;

  Future<void> _decide(
    BuildContext context,
    WidgetRef ref,
    String state,
  ) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    final bool laptop = LaptopLayout.of(context);
    try {
      await ref.read(suggestionRepositoryProvider).decide(suggestion.id, state);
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AuroraCard(
        radius: theme.radii.r24,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              suggestion.title,
              style: auroraSans(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                height: 1.3,
                color: c.ink,
              ),
            ),
            if (suggestion.body.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                suggestion.body,
                style: theme.text.body16.copyWith(color: c.mute),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              children: <Widget>[
                if (onAccept != null)
                  AuroraPillButton(
                    label: 'Yes',
                    minHeight: 46,
                    semanticLabel: 'Yes to: ${suggestion.title}',
                    onPressed: () => onAccept!(suggestion),
                  ),
                AuroraPillButton(
                  label: 'No',
                  kind: AuroraPillButtonKind.soft,
                  minHeight: 46,
                  semanticLabel: 'No to: ${suggestion.title}',
                  onPressed: () => _decide(context, ref, 'dismissed'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
