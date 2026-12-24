/// Settings in the browser. Only the panes a computer can change are listed;
/// everything else belongs to the phone and says so.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/insights/analytics_pane.dart';
import '../ui/money/money_format.dart';
import '../ui/money/money_providers.dart';
import '../ui/settings/settings_format.dart';
import '../ui/settings/settings_icons.dart';
import '../ui/settings/settings_list.dart';
import '../ui/settings/settings_page.dart';
import '../ui/settings/settings_providers.dart';
import '../ui/settings/settings_values.dart';
import '../ui/shared/shared.dart';
import '../ui/today/agenda_data.dart' show groupsProvider;

/// The panes a computer may open, in the design's two groups.
const List<SettingsSection> webSettingsSections = <SettingsSection>[
  SettingsSection('You', <String>['goals', 'money', 'groups', 'mem']),
  SettingsSection('Aurora', <String>['suggestions', 'today', 'log']),
];

const Set<String> webSettingsPanes = <String>{
  'goals',
  'money',
  'groups',
  'mem',
  'suggestions',
  'today',
  'log',
};

/// True when [pane] exists on the phone but cannot be changed from a browser.
bool isPhoneOnlyPane(String pane) =>
    settingsPaneTitles.containsKey(pane) && !webSettingsPanes.contains(pane);

class WebSettingsView extends ConsumerWidget {
  const WebSettingsView({
    super.key,
    required this.pane,
    required this.onPane,
    required this.scrollController,
  });

  final String? pane;
  final ValueChanged<String?> onPane;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String? current = pane != null && settingsPaneTitles.containsKey(pane)
        ? pane
        : null;

    if (current != null && isPhoneOnlyPane(current)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _PaneHeader(
            title: settingsPaneTitles[current]!,
            onBack: () => onPane(null),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'This is set on your phone.',
                  textAlign: TextAlign.center,
                  style: theme.text.title18.copyWith(color: c.mute),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (current != null) {
      return SettingsPage(
        key: ValueKey<String>('web-settings-$current'),
        initialPane: current,
        onBack: () => onPane(null),
        analyticsBuilder: (VoidCallback onBack) =>
            AnalyticsPane(onBack: onBack),
      );
    }

    final Map<String, Setting>? all = ref.watch(settingsProvider).value;
    final SettingsValues values = SettingsValues(ref, all);
    final Map<String, SettingsNow> nows = _nowLabels(ref, values);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _PaneHeader(title: 'Settings'),
        Expanded(
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: <Widget>[
              SettingsNameCard(all: all, v: values),
              for (final SettingsSection section
                  in webSettingsSections) ...<Widget>[
                const SizedBox(height: 14),
                SettingsSectionGroup(
                  title: section.title,
                  children: <Widget>[
                    for (final String id in section.paneIds)
                      SettingsPaneRow(
                        title: settingsPaneTitles[id]!,
                        now: nows[id] ?? const SettingsNow(''),
                        icon: settingsIconPaths[id]!,
                        onTap: () => onPane(id),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Map<String, SettingsNow> _nowLabels(WidgetRef ref, SettingsValues v) {
    final String goalsNow =
        '${fmtInt(v.intOf(SettingKeys.kcalGoal, fallback: 2100))} kcal, '
        '${v.intOf(SettingKeys.proteinGoalG, fallback: 120)} g protein';

    final String currency = ref.watch(currencyProvider);
    final List<Category> cats =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final int budget = cats
        .where((Category c) => c.kind == 'expense')
        .fold<int>(0, (int s, Category c) => s + (c.monthlyLimitMinor ?? 0));
    final String moneyNow =
        '${formatWhole(budget, currency: currency)} a month';

    final List<TaskGroup> groups =
        ref.watch(groupsProvider).value ?? const <TaskGroup>[];
    final String groupsNow = groups.isEmpty
        ? 'None yet'
        : groups.map((TaskGroup g) => g.name).join(', ');

    final bool memOn = v.boolOf(SettingKeys.useMemory);
    final int memCount = ref.watch(memoryFactsProvider).value?.length ?? 0;
    final String memNow = settingsMemoryLabel(on: memOn, count: memCount);

    int sugOn(String key) => v.boolOf(key) ? 1 : 0;
    final int sugCount =
        sugOn(SettingKeys.suggestionsSchedule) +
        sugOn(SettingKeys.suggestionsFood) +
        sugOn(SettingKeys.suggestionsMoney) +
        sugOn(SettingKeys.suggestionsInsights);
    final String suggestionsNow = sugCount == 4
        ? 'All on'
        : sugCount == 0
        ? 'All off'
        : '$sugCount of 4 on';

    final String themeMode = v.stringOf(SettingKeys.theme, fallback: 'auto');
    final AuroraLook look = AuroraLook.fromId(
      v.stringOf(SettingKeys.colourLook, fallback: 'aurora'),
    );
    final String todayNow = settingsAppearanceLabel(look.name, themeMode);

    final bool tracking = v.boolOf(SettingKeys.trackChanges, fallback: true);
    final int logTotal = ref.watch(analyticsTotalProvider).value ?? 0;
    final String logNow = settingsAnalyticsLabel(
      tracking: tracking,
      total: logTotal,
    );

    return <String, SettingsNow>{
      'goals': SettingsNow(goalsNow),
      'money': SettingsNow(moneyNow),
      'groups': SettingsNow(groupsNow),
      'mem': SettingsNow(memNow),
      'suggestions': SettingsNow(suggestionsNow),
      'today': SettingsNow(todayNow),
      'log': SettingsNow(logNow),
    };
  }
}

class _PaneHeader extends StatelessWidget {
  const _PaneHeader({required this.title, this.onBack});

  final String title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: <Widget>[
          if (onBack != null) ...<Widget>[
            AuroraIconButton(
              icon: Icon(Icons.chevron_left, size: 22, color: c.ink),
              semanticLabel: 'Back',
              onPressed: onBack,
              backgroundColor: c.card,
              foregroundColor: c.ink,
              iconSize: 22,
              visualSize: 48,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(child: AuroraScriptTitle(title, style: theme.text.script34)),
        ],
      ),
    );
  }
}
