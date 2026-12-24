/// Settings: the list of panes and every pane itself — Calendar, Your own
/// keys, Daily goals, Money, Reminders, Appearance, Suggestions, Talk and
/// camera, Memory, Analytics, Updates and Your data.
///
/// Every value is read from and written to `settingsRepositoryProvider`
/// (through [SettingsValues]); the Analytics pane content comes from
/// [analyticsBuilder].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../agent/remote/remote_agent.dart';
import '../../app_providers.dart';
import '../../data/data.dart';
import '../../link/link_ports.dart';
import '../../online/online_ports.dart';
import '../../platform/reminders/reminders.dart' show NotificationAccess;
import '../../platform/updates/updates.dart';
import '../money/money_format.dart';
import '../money/money_providers.dart';
import '../shared/shared.dart';
import '../today/agenda_data.dart' show groupsProvider;
import 'calendar_pane.dart';
import 'computer_pane.dart';
import 'data_pane.dart';
import 'groups_pane.dart';
import 'keys_pane.dart';
import 'memory/memory_pane.dart';
import 'money_pane.dart';
import 'online/online_pane.dart';
import 'online/online_providers.dart';
import 'online/online_text.dart';
import 'own_service_rows.dart';
import 'settings_format.dart';
import 'settings_icons.dart';
import 'settings_list.dart';
import 'settings_panes_a.dart';
import 'settings_providers.dart';
import 'settings_services.dart';
import 'settings_values.dart';
import 'updates_pane.dart';

/// Pane id -> title, in the design's list order.
const Map<String, String> settingsPaneTitles = <String, String>{
  'cal': 'Calendar',
  'keys': 'Your own keys',
  'goals': 'Daily goals',
  'money': 'Money',
  'reminders': 'Reminders',
  'today': 'Appearance',
  'suggestions': 'Suggestions',
  'talk': 'Talk and camera',
  'groups': 'Task groups',
  'mem': 'Memory',
  'log': 'Analytics',
  'upd': 'Updates',
  'data': 'Your data',
  'web': 'Use on your computer',
};

/// The Settings page. [initialPane] opens straight into a pane; null (or an
/// unknown id) shows the list. [analyticsBuilder] builds the Analytics
/// pane content and receives the way back to the list.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({
    super.key,
    this.onBack,
    this.initialPane,
    this.analyticsBuilder,
  });

  /// Back at the root of the list.
  final VoidCallback? onBack;

  /// A pane id from [settingsPaneTitles] to open first.
  final String? initialPane;

  /// Builds the Analytics pane; gets the back-to-list callback.
  final Widget Function(VoidCallback onBack)? analyticsBuilder;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage>
    with WidgetsBindingObserver {
  String? _pane;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final String? p = widget.initialPane;
    _pane = p != null && (settingsPaneTitles.containsKey(p) || p == 'net')
        ? p
        : null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The system prompt and the settings screen both end in a resume.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(notificationAccessProvider);
    }
  }

  void _back() {
    if (_pane != null) {
      setState(() => _pane = null);
      return;
    }
    widget.onBack?.call();
  }

  void _leave() {
    // The design's "Not now" on update screens leaves Settings entirely.
    widget.onBack?.call();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Map<String, Setting>? all = ref.watch(settingsProvider).value;
    final SettingsValues v = SettingsValues(ref, all);
    final String? pane = _pane;

    // Analytics has its own header and its own scrolling list, so it takes
    // the whole page. Inside the list below it has no height and stays blank.
    if (pane == 'log' && widget.analyticsBuilder != null) {
      return widget.analyticsBuilder!(_back);
    }

    // The header sits below the phone's status bar while the list scrolls
    // under the header, not under the status bar. Analytics adds this space
    // itself, so the two paths never double it.
    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          // Header: back button + script title, like the design's 52px top.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: <Widget>[
                AuroraIconButton(
                  icon: Icon(Icons.chevron_left, size: 22, color: c.ink),
                  semanticLabel: 'Back',
                  onPressed: _back,
                  backgroundColor: c.card,
                  foregroundColor: c.ink,
                  iconSize: 22,
                  visualSize: 48,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AuroraScriptTitle(
                    pane == null ? 'Settings' : _paneTitle(pane),
                    style: theme.text.script34,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: <Widget>[
                if (pane == null)
                  _root(context, ref, v, all)
                else
                  _paneBody(context, ref, v, pane),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _paneTitle(String pane) =>
      settingsPaneTitles[pane] ?? (pane == 'net' ? 'Aurora online' : '');

  // ---- the list ----

  Widget _root(
    BuildContext context,
    WidgetRef ref,
    SettingsValues v,
    Map<String, Setting>? all,
  ) {
    final Map<String, SettingsNow> nows = _nowLabels(ref, v);
    final bool hasComputerLink = ref.watch(computerLinkProvider) != null;
    final OnlineAccount? online = ref.watch(onlineAccountProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SettingsNameCard(all: all, v: v),
        for (final SettingsSection section in settingsSections) ...<Widget>[
          const SizedBox(height: 14),
          SettingsSectionGroup(
            title: section.title,
            children: <Widget>[
              for (final String id in section.paneIds) ...<Widget>[
                if (id != 'web' || hasComputerLink)
                  SettingsPaneRow(
                    title: settingsPaneTitles[id]!,
                    now: nows[id] ?? const SettingsNow(''),
                    icon: settingsIconPaths[id]!,
                    onTap: () => setState(() => _pane = id),
                  ),
                if (id == 'web' && online != null)
                  SettingsPaneRow(
                    title: 'Aurora online',
                    now: nows['net'] ?? const SettingsNow('Off'),
                    icon: settingsOnlineIconPath,
                    onTap: () => setState(() => _pane = 'net'),
                  ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  /// The "now" subtitle for each pane in the list.
  Map<String, SettingsNow> _nowLabels(WidgetRef ref, SettingsValues v) {
    final SettingsValues vv = v;

    // Calendar.
    final List<String> connected =
        ref.watch(calendarConnectedProvider).value ?? const <String>[];
    final CalendarsPort calPort = ref.watch(calendarsPortProvider);
    final String calNow = connected.isEmpty
        ? 'Not connected'
        : CalendarPane.listedPublic(calPort.providers, connected);

    // Keys.
    final Map<String, String> saved =
        ref.watch(savedKeysProvider).value ?? const <String, String>{};
    final List<OwnServiceView> ownServices =
        ref.watch(ownServicesListProvider).value ?? const <OwnServiceView>[];
    final String ai = vv.stringOf(kPreferredAgentSetting, fallback: 'builtin');
    final String voice = vv.stringOf(kVoiceProviderSetting, fallback: 'phone');
    String? aiInUse;
    if (saved.containsKey(ai)) {
      aiInUse = _agentName(ai);
    } else if (isOwnServiceId(ai)) {
      aiInUse = ownServiceById(ownServices, ai)?.name;
    }
    String? voiceInUse;
    if (saved.containsKey(voice)) {
      voiceInUse = _voiceName(voice);
    } else if (isOwnServiceId(voice)) {
      voiceInUse = ownServiceById(ownServices, voice)?.name;
    }
    final List<String> own = <String>[
      if (aiInUse != null) '$aiInUse agent',
      if (voiceInUse != null) '$voiceInUse voice',
    ];
    final String keysNow = own.isEmpty
        ? 'Add one to use your own AI'
        : own.join(', ');

    // Goals.
    final String goalsNow =
        '${fmtInt(vv.intOf(SettingKeys.kcalGoal, fallback: 2100))} kcal, '
        '${vv.intOf(SettingKeys.proteinGoalG, fallback: 120)} g protein';

    // Money.
    final String currency = ref.watch(currencyProvider);
    final List<Category> cats =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final int budget = cats
        .where((Category c) => c.kind == 'expense')
        .fold<int>(0, (int s, Category c) => s + (c.monthlyLimitMinor ?? 0));
    final String moneyNow =
        '${formatWhole(budget, currency: currency)} a month';

    // Reminders.
    final NotificationAccess? access = ref
        .watch(notificationAccessProvider)
        .value;
    final bool notificationsOff =
        access == NotificationAccess.denied ||
        access == NotificationAccess.permanentlyDenied;
    final SettingsNow remindersNow = notificationsOff
        ? const SettingsNow('Notifications are off', tone: SettingsTone.bad)
        : SettingsNow(
            settingsQuietHoursLabel(
              vv.boolOf(SettingKeys.quietHours),
              vv.intOf(SettingKeys.quietFromMinutes, fallback: 1320),
              vv.intOf(SettingKeys.quietToMinutes, fallback: 420),
            ),
          );

    // Appearance.
    final String theme = vv.stringOf(SettingKeys.theme, fallback: 'auto');
    final AuroraLook look = AuroraLook.fromId(
      vv.stringOf(SettingKeys.colourLook, fallback: 'aurora'),
    );
    final String appearanceNow = settingsAppearanceLabel(look.name, theme);

    // Suggestions.
    int sugOn(String k) => vv.boolOf(k) ? 1 : 0;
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

    // Talk.
    final String talkNow = vv.boolOf(SettingKeys.askBeforeAdding)
        ? 'Asks before adding'
        : 'Adds straight away';

    // Task groups.
    final List<TaskGroup> groups =
        ref.watch(groupsProvider).value ?? const <TaskGroup>[];
    final String groupsNow = groups.isEmpty
        ? 'None yet'
        : groups.map((TaskGroup g) => g.name).join(', ');

    // Memory.
    final bool memOn = vv.boolOf(SettingKeys.useMemory);
    final int memCount = ref.watch(memoryFactsProvider).value?.length ?? 0;
    final String memNow = settingsMemoryLabel(on: memOn, count: memCount);

    // Analytics.
    final bool tracking = vv.boolOf(SettingKeys.trackChanges, fallback: true);
    final int logTotal = ref.watch(analyticsTotalProvider).value ?? 0;
    final String logNow = settingsAnalyticsLabel(
      tracking: tracking,
      total: logTotal,
    );

    // Updates.
    final UpdateState? upd = ref.watch(updateStateProvider).value;
    final UpdatesPort port = ref.watch(updatesPortProvider);
    final DateTime now = ref.watch(appClockProvider).now();
    final SettingsNow updNow = switch (upd) {
      UpdateFound(:final info) => SettingsNow(
        'Update available, ${info.versionName}',
        tone: SettingsTone.link,
      ),
      UpdateReadyToInstall(:final info) => SettingsNow(
        'Update available, ${info.versionName}',
        tone: SettingsTone.link,
      ),
      UpdateNeedsPermission(:final info) => SettingsNow(
        'Update available, ${info.versionName}',
        tone: SettingsTone.link,
      ),
      UpdateDownloading(:final info) => SettingsNow(
        'Downloading ${info.versionName}',
      ),
      _ => SettingsNow(
        settingsVersionLabel(port.currentVersion, port.lastCheckedAt, now),
      ),
    };

    // Your data.
    final int tasks = ref.watch(taskCountProvider).value ?? 0;
    final int habits = ref.watch(habitCountProvider).value ?? 0;
    final String dataNow = settingsDataLabel(tasks, habits);

    // Use on your computer.
    final ComputerLink? computerLink = ref.watch(computerLinkProvider);
    final ComputerLinkState? webState = computerLink == null
        ? null
        : ref.watch(computerLinkStateProvider).value ?? computerLink.state;
    String webNow = 'Off';
    SettingsTone webTone = SettingsTone.normal;
    if (webState != null && (webState.on || webState.starting)) {
      webTone = SettingsTone.link;
      webNow = webState.computers.isEmpty
          ? 'On, waiting for a computer'
          : '${webState.computers.first.name} connected';
    }

    // Aurora online.
    final OnlineAccount? online = ref.watch(onlineAccountProvider);
    final OnlineState onlineState = online == null
        ? const OnlineState()
        : watchOnlineState(ref, online);

    return <String, SettingsNow>{
      'cal': SettingsNow(calNow),
      'keys': SettingsNow(keysNow),
      'goals': SettingsNow(goalsNow),
      'money': SettingsNow(moneyNow),
      'reminders': remindersNow,
      'today': SettingsNow(appearanceNow),
      'suggestions': SettingsNow(suggestionsNow),
      'talk': SettingsNow(talkNow),
      'groups': SettingsNow(groupsNow),
      'mem': SettingsNow(memNow),
      'log': SettingsNow(logNow),
      'upd': updNow,
      'data': SettingsNow(dataNow),
      'web': SettingsNow(webNow, tone: webTone),
      'net': SettingsNow(
        onlineStateLabel(onlineState),
        tone: onlineStateTone(onlineState),
      ),
    };
  }

  static String _agentName(String id) {
    const Map<String, String> names = <String, String>{
      'claude': 'Claude',
      'openai': 'OpenAI',
      'gemini': 'Gemini',
    };
    return names[id] ?? id;
  }

  static String _voiceName(String id) {
    const Map<String, String> names = <String, String>{
      'openai': 'OpenAI',
      'eleven': 'ElevenLabs',
      'deepgram': 'Deepgram',
    };
    return names[id] ?? id;
  }

  // ---- one pane ----

  Widget _paneBody(
    BuildContext context,
    WidgetRef ref,
    SettingsValues v,
    String pane,
  ) {
    return switch (pane) {
      'cal' => CalendarPane(v: v),
      'keys' => KeysPane(v: v),
      'goals' => buildGoalsPane(v),
      'money' => MoneyPane(v: v),
      'reminders' => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          RemindersPaneRows(v: v),
          const SizedBox(height: 4),
          settingsPaneNote(
            'You can change the timing of a single reminder by tapping '
            'it on Today.',
          ),
        ],
      ),
      'today' => buildAppearancePane(v),
      'suggestions' => buildSuggestionsPane(v),
      'talk' => buildTalkPane(v, ref),
      'groups' => const GroupsPane(),
      'mem' => MemoryPane(v: v),
      'log' => const AuroraEmptyState(
        title: 'Analytics',
        message: "Analytics isn't available yet.",
      ),
      'upd' => UpdatesPane(v: v, onLeave: _leave),
      'data' => DataPane(v: v),
      'web' => ComputerPane(v: v),
      'net' => const OnlinePane(),
      _ => const SizedBox.shrink(),
    };
  }
}
