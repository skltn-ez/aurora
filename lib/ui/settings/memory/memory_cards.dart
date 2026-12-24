/// The cards inside the Memory pane: the noticed-pattern proposal card,
/// the "What I know about you" facts card and one fact row.
library;

import 'package:material_ui/material_ui.dart';

import '../../../data/data.dart';
import '../../shared/shared.dart';
import '../settings_format.dart';

/// The calm pill card asking about a noticed pattern.
class MemoryProposalCard extends StatelessWidget {
  const MemoryProposalCard({
    super.key,
    required this.proposal,
    required this.onYes,
    required this.onNo,
  });

  final MemoryProposal proposal;
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String why = proposal.sourceDetail.isEmpty
        ? 'I noticed a pattern'
        : proposal.sourceDetail;
    return Semantics(
      container: true,
      label: 'Should I remember this?',
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: c.calmPill,
          borderRadius: BorderRadius.circular(theme.radii.r28),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Should I remember this?',
              style: theme.text.body15.copyWith(color: c.calmOnMute),
            ),
            const SizedBox(height: 4),
            Text(
              proposal.content,
              style: auroraSans(
                fontSize: 19,
                fontWeight: FontWeight.w600,
                height: 1.3,
                color: c.calmOnPill,
              ),
            ),
            const SizedBox(height: 4),
            Text(why, style: theme.text.body15.copyWith(color: c.calmOnMute)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _ProposalButton(
                  label: 'Remember',
                  background: c.calmOnPill,
                  foreground: c.calmPill,
                  onTap: onYes,
                ),
                _ProposalButton(
                  label: "No, don't",
                  background: c.calmPill2,
                  foreground: c.calmOnPill,
                  onTap: onNo,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProposalButton extends StatelessWidget {
  const _ProposalButton({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(theme.radii.r22),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.text.body15.copyWith(
            fontWeight: FontWeight.w600,
            color: foreground,
          ),
        ),
      ),
    );
  }
}

/// The "What I know about you" card.
class MemoryFactsCard extends StatelessWidget {
  const MemoryFactsCard({
    super.key,
    required this.facts,
    required this.onAdd,
    required this.children,
    required this.faded,
  });

  final List<MemoryFact> facts;
  final VoidCallback onAdd;
  final List<Widget> children;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Opacity(
      opacity: faded ? 0.5 : 1,
      child: AuroraCard(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
        radius: 28,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'What I know about you',
                    style: theme.text.title18.copyWith(color: c.ink),
                  ),
                ),
                AuroraPressable(
                  onTap: onAdd,
                  semanticLabel: 'Add a memory',
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: c.soft,
                      borderRadius: BorderRadius.circular(theme.radii.r22),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '+ Add',
                      style: theme.text.body15.copyWith(
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (facts.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 8),
                child: Text(
                  'Nothing yet. Tell me "remember that I\'m vegetarian", '
                  'or add something here.',
                  style: theme.text.body15.copyWith(color: c.mute),
                ),
              )
            else
              ...children,
          ],
        ),
      ),
    );
  }
}

/// One fact row: the text, where it came from, and a chevron.
class MemoryFactRow extends StatelessWidget {
  const MemoryFactRow({super.key, required this.fact, required this.onOpen});

  final MemoryFact fact;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onOpen,
      semanticLabel: '${fact.content}. ${memoryFromText(fact)}',
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    fact.content,
                    style: theme.text.body16.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    memoryFromText(fact),
                    style: theme.text.body15.copyWith(color: c.mute2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.chevron_right, size: 16, color: c.mute2),
          ],
        ),
      ),
    );
  }
}
