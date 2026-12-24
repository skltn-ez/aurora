/// Settings > Memory: the noticed-pattern card, facts grouped by topic
/// with where they came from, add/edit/delete with Undo, clear all with a
/// confirmation and the clearAll handle's Undo, the two switches, and the
/// note about what is sent to the AI service.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app_providers.dart';
import '../../../data/data.dart';
import '../../../online/online_ports.dart';
import '../../shared/shared.dart';
import '../online/online_providers.dart';
import '../online/online_text.dart';
import '../settings_format.dart';
import '../settings_panes_a.dart';
import '../settings_providers.dart';
import '../settings_rows.dart';
import '../settings_undo.dart';
import '../settings_values.dart';
import 'memory_cards.dart';
import 'memory_sheet.dart';

/// Settings > Memory.
class MemoryPane extends ConsumerWidget {
  const MemoryPane({super.key, required this.v});

  final SettingsValues v;

  Future<void> _forgetEverything(BuildContext context, WidgetRef ref) async {
    final MemoryRepository repo = ref.read(memoryRepositoryProvider);
    final MemoryUndoHandle handle = await repo.clearAll();
    if (!context.mounted) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    showSettingsToast(
      messenger,
      'Everything forgotten',
      actionLabel: 'Undo',
      onAction: () {
        handle.restore().catchError((Object _) {
          showSettingsToast(messenger, "Couldn't undo that. Try again.");
        });
      },
    );
  }

  /// The clear-all confirmation sheet, then the clear.
  Future<void> _confirmForgetAll(BuildContext context, WidgetRef ref) async {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool? go = await showAuroraBottomSheet<bool>(
      context: context,
      semanticLabel: 'Forget everything',
      builder: (BuildContext sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Forget everything?',
            style: theme.text.title24.copyWith(color: c.ink),
          ),
          const SizedBox(height: 6),
          Text(
            'Everything I know about you is removed. Your tasks, habits, '
            'meals and money stay.',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
          const SizedBox(height: 16),
          AuroraPillButton(
            label: 'Forget everything',
            kind: AuroraPillButtonKind.danger,
            expanded: true,
            minHeight: 56,
            onPressed: () => Navigator.of(sheetContext).pop(true),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: AuroraPillButton(
              label: 'Keep it',
              kind: AuroraPillButtonKind.soft,
              minHeight: 56,
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
          ),
        ],
      ),
    );
    if (go == true && context.mounted) {
      await _forgetEverything(context, ref);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool on = v.boolOf(SettingKeys.useMemory);
    final bool noticing = v.boolOf(SettingKeys.noticePatterns);
    final OnlineAccount? onlineAccount = ref.watch(onlineAccountProvider);
    final bool onlineOn =
        onlineAccount != null &&
        onlineInUse(watchOnlineState(ref, onlineAccount));
    final List<MemoryFact> facts =
        ref.watch(memoryFactsProvider).value ?? const <MemoryFact>[];
    final MemoryProposal? proposal = ref
        .watch(pendingMemoryProposalProvider)
        .value;
    final bool asks = proposal != null && on && noticing;

    // Facts grouped by topic, in the design's order, empty groups hidden.
    final List<Widget> groupChildren = <Widget>[];
    for (final String topic in MemoryTopics.all) {
      final List<MemoryFact> rows = <MemoryFact>[
        for (final MemoryFact f in facts)
          if (f.topic == topic) f,
      ];
      if (rows.isEmpty) continue;
      groupChildren.add(
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 2),
          child: Text(
            memoryTopicNames[topic] ?? topic,
            style: AuroraTheme.of(context).text.body15.copyWith(
              fontWeight: FontWeight.w600,
              color: AuroraTheme.of(context).mute,
            ),
          ),
        ),
      );
      for (final MemoryFact f in rows) {
        groupChildren.add(
          MemoryFactRow(
            fact: f,
            onOpen: () => showMemorySheet(context, ref, fact: f),
          ),
        );
      }
    }

    final MemoryProposal? pending = proposal;
    final List<Widget> content = <Widget>[
      if (asks && pending != null)
        MemoryProposalCard(
          proposal: pending,
          onYes: () => _answer(context, ref, pending.id, yes: true),
          onNo: () => _answer(context, ref, pending.id, yes: false),
        ),
      MemoryFactsCard(
        facts: facts,
        onAdd: () => showMemorySheet(context, ref),
        faded: !on,
        children: groupChildren,
      ),
      const SizedBox(height: 14),
      SettingsRowsCard(
        children: <Widget>[
          SettingsSwitchRow(
            label: 'Use memory',
            sub: 'When I plan, suggest and answer',
            value: on,
            onChanged: (bool x) => v.setBool(SettingKeys.useMemory, x),
          ),
          if (on)
            SettingsSwitchRow(
              label: 'Notice patterns',
              sub: 'I always ask before I save one',
              value: noticing,
              onChanged: (bool x) => v.setBool(SettingKeys.noticePatterns, x),
            ),
          if (facts.isNotEmpty)
            SettingsActionRow(
              label: 'Forget everything',
              sub: 'Your tasks and data stay',
              cta: 'Forget',
              danger: true,
              onTap: () => _confirmForgetAll(context, ref),
            ),
        ],
      ),
      const SizedBox(height: 4),
      settingsPaneNote(
        on
            ? 'Memories are kept on this phone'
                  '${onlineOn ? ' and, locked, in your online copy' : ''}. '
                  'When you ask me something, the ones I need go to the AI '
                  'service that answers. I never keep passwords or card '
                  'numbers.'
            : 'Memory is off. I keep what is here but do not use it or '
                  'add to it.',
      ),
    ];
    return Column(mainAxisSize: MainAxisSize.min, children: content);
  }

  Future<void> _answer(
    BuildContext context,
    WidgetRef ref,
    String proposalId, {
    required bool yes,
  }) async {
    final MemoryRepository repo = ref.read(memoryRepositoryProvider);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (!yes) {
      await repo.decline(proposalId);
      showSettingsToast(messenger, "I won't remember that");
      return;
    }
    MemoryResult? result;
    UndoableAction action;
    try {
      action = await runSettingsWrite(history, () async {
        result = await repo.accept(proposalId);
      });
    } catch (_) {
      showSettingsToast(messenger, "I won't remember that");
      return;
    }
    if (result is MemorySaved) {
      showSettingsToast(
        messenger,
        "I'll remember that",
        actionLabel: action.isEmpty ? null : 'Undo',
        onAction: action.isEmpty
            ? null
            : settingsUndoAction(messenger, history, action),
      );
    } else {
      showSettingsToast(messenger, "I won't remember that");
    }
  }
}
