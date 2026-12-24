/// The simpler Settings panes: Daily goals, Appearance, Suggestions,
/// Talk and camera, and Reminders. Each returns the pane's content widgets
/// (rows card plus note) for [SettingsPage].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../agent/remote/remote_agent.dart';
import '../../data/data.dart';
import '../../platform/reminders/reminders.dart';
import '../../platform/voice/src/voice_service.dart' show kVoiceServiceSetting;
import '../shared/shared.dart';
import '../today/greetings.dart';
import 'look_previews.dart';
import 'own_service_rows.dart';
import 'settings_format.dart';
import 'settings_lead_row.dart';
import 'settings_providers.dart';
import 'settings_rows.dart';
import 'settings_services.dart';
import 'settings_undo.dart';
import 'settings_values.dart';

/// The small grey note under a pane's rows card.
Widget settingsPaneNote(String text) {
  return Builder(
    builder: (BuildContext context) {
      final AuroraTheme theme = AuroraTheme.of(context);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Text(text, style: theme.text.body15.copyWith(color: theme.mute)),
      );
    },
  );
}

/// Rows card plus note, the shape most panes share.
Widget settingsPaneBody(List<Widget> rows, String note) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      SettingsRowsCard(children: rows),
      const SizedBox(height: 4),
      settingsPaneNote(note),
    ],
  );
}

List<AuroraSegmentedOption<String>> _options(List<(String, String)> pairs) =>
    <AuroraSegmentedOption<String>>[
      for (final (String id, String label) in pairs)
        AuroraSegmentedOption<String>(value: id, label: label),
    ];

/// Settings > Daily goals.
Widget buildGoalsPane(SettingsValues v) {
  Widget stepperRow(
    String key,
    String label,
    int by,
    String Function(int) show,
  ) {
    final int cur = v.intOf(key);
    return SettingsStepperRow(
      label: label,
      value: show(cur),
      onDecrease: () {
        final int next = cur - by;
        v.setInt(key, next < by ? by : next);
      },
      onIncrease: () => v.setInt(key, cur + by),
    );
  }

  return settingsPaneBody(<Widget>[
    stepperRow(SettingKeys.kcalGoal, 'Calories', 50, fmtInt),
    stepperRow(SettingKeys.proteinGoalG, 'Protein', 5, (int n) => '$n g'),
    stepperRow(SettingKeys.carbsGoalG, 'Carbs', 5, (int n) => '$n g'),
    stepperRow(SettingKeys.fatGoalG, 'Fat', 5, (int n) => '$n g'),
  ], 'Food and Insights use these numbers straight away.');
}

/// Settings > Appearance (the design's `today` pane).
Widget buildAppearancePane(SettingsValues v) {
  final String theme = v.stringOf(SettingKeys.theme, fallback: 'auto');
  final String view = v.stringOf(SettingKeys.habitView, fallback: 'stack');
  final AuroraLook look = AuroraLook.fromId(
    v.stringOf(SettingKeys.colourLook, fallback: 'aurora'),
  );
  final AuroraFaceKind face = AuroraFaceKind.fromId(
    v.stringOf(SettingKeys.assistantFace, fallback: 'smile'),
  );
  return settingsPaneBody(
    <Widget>[
      SettingsRowFrame(
        label: 'Colours',
        sub: look.description,
        below: <Widget>[
          LookPreviews(
            selected: look,
            onSelected: (AuroraLook picked) =>
                v.setString(SettingKeys.colourLook, picked.id),
          ),
        ],
      ),
      SettingsPickRow<String>(
        label: 'Light or dark',
        options: _options(const <(String, String)>[
          ('light', 'Light'),
          ('dark', 'Dark'),
          ('auto', 'Match phone'),
        ]),
        selected: theme,
        onSelected: (String t) => v.setString(SettingKeys.theme, t),
      ),
      SettingsRowFrame(
        label: 'Assistant',
        below: <Widget>[
          _FacePicker(
            selected: face,
            onSelected: (AuroraFaceKind picked) =>
                v.setString(SettingKeys.assistantFace, picked.id),
          ),
        ],
      ),
      SettingsSwitchRow(
        label: 'Playful greetings',
        sub:
            'Off: a plain "${greetWith(greetMorning.first, v.stringOf(SettingKeys.userName))}"',
        value: v.boolOf(SettingKeys.playfulGreetings, fallback: true),
        onChanged: (bool x) => v.setBool(SettingKeys.playfulGreetings, x),
      ),
      SettingsPickRow<String>(
        label: 'Show habits as',
        options: _options(const <(String, String)>[
          ('stack', 'Stacked cards'),
          ('row', 'Side by side'),
        ]),
        selected: view,
        onSelected: (String h) => v.setString(SettingKeys.habitView, h),
      ),
    ],
    view == 'stack'
        ? 'Swipe left for the next habit, right for the one before.'
        : 'Tap a habit to add to it. Drag sideways to see the others.',
  );
}

/// The three assistant faces side by side, as in the design's faces grid.
class _FacePicker extends StatelessWidget {
  const _FacePicker({required this.selected, required this.onSelected});

  final AuroraFaceKind selected;
  final ValueChanged<AuroraFaceKind> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final AuroraFaceKind kind in AuroraFaceKind.values) ...<Widget>[
            if (kind != AuroraFaceKind.values.first) const SizedBox(width: 10),
            Expanded(
              child: _FaceOption(
                kind: kind,
                selected: kind == selected,
                onTap: onSelected,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FaceOption extends StatelessWidget {
  const _FaceOption({
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final AuroraFaceKind kind;
  final bool selected;
  final ValueChanged<AuroraFaceKind> onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      semanticLabel: kind.name,
      selected: selected,
      onTap: () => onTap(kind),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(24),
              boxShadow: selected
                  ? <BoxShadow>[BoxShadow(color: c.ink, spreadRadius: 3)]
                  : const <BoxShadow>[],
            ),
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: AuroraFace(kind: kind, size: 56),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            kind.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.text.body15.copyWith(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? c.ink : c.mute,
            ),
          ),
        ],
      ),
    );
  }
}

/// Settings > Suggestions.
Widget buildSuggestionsPane(SettingsValues v) {
  return settingsPaneBody(<Widget>[
    SettingsSwitchRow(
      label: 'Schedule changes',
      sub: 'On Today, when a plan keeps slipping',
      value: v.boolOf(SettingKeys.suggestionsSchedule),
      onChanged: (bool x) => v.setBool(SettingKeys.suggestionsSchedule, x),
    ),
    SettingsSwitchRow(
      label: 'Food tips',
      sub: 'In Food, based on your goals',
      value: v.boolOf(SettingKeys.suggestionsFood),
      onChanged: (bool x) => v.setBool(SettingKeys.suggestionsFood, x),
    ),
    SettingsSwitchRow(
      label: 'Money tips',
      sub: 'In Money, when a limit gets close',
      value: v.boolOf(SettingKeys.suggestionsMoney),
      onChanged: (bool x) => v.setBool(SettingKeys.suggestionsMoney, x),
    ),
    SettingsSwitchRow(
      label: 'Weekly changes',
      sub: 'In Insights, from last week',
      value: v.boolOf(SettingKeys.suggestionsInsights),
      onChanged: (bool x) => v.setBool(SettingKeys.suggestionsInsights, x),
    ),
  ], 'I only suggest. Nothing moves until you say yes.');
}

/// Settings > Talk and camera.
Widget buildTalkPane(SettingsValues v, WidgetRef ref) {
  final bool ask = v.boolOf(SettingKeys.askBeforeAdding);
  final List<OwnServiceView> services =
      ref.watch(ownServicesListProvider).value ?? const <OwnServiceView>[];
  final String? ownVoice = speakableVoiceName(
    v.stringOf(kVoiceServiceSetting, fallback: 'phone'),
    services,
  );
  return settingsPaneBody(<Widget>[
    SettingsSwitchRow(
      label: 'Ask before adding',
      sub: 'You see the task or meal first',
      value: ask,
      onChanged: (bool x) => v.setBool(SettingKeys.askBeforeAdding, x),
    ),
    SettingsSwitchRow(
      label: 'Send when I stop talking',
      sub: 'Off: your words wait for you to check',
      value: v.boolOf(SettingKeys.sendAfterSpeaking),
      onChanged: (bool x) => v.setBool(SettingKeys.sendAfterSpeaking, x),
    ),
    SettingsPickRow<String>(
      label: 'Read answers aloud',
      options: _options(const <(String, String)>[
        ('always', 'Always'),
        ('spoken', 'When I speak'),
        ('never', 'Never'),
      ]),
      selected: v.readAloudWhenValue().name,
      onSelected: (String id) => v.setString(SettingKeys.readAloudWhen, id),
      wrap: true,
    ),
    if (ownVoice != null)
      SettingsSwitchRow(
        label: 'Use my $ownVoice voice',
        sub: 'Sounds more natural and uses your credit',
        value: v.boolOf(SettingKeys.readAloudOwnVoice),
        onChanged: (bool x) => v.setBool(SettingKeys.readAloudOwnVoice, x),
      ),
    SettingsSwitchRow(
      label: 'Keep food photos',
      sub: 'Show them next to the meal',
      value: v.boolOf(SettingKeys.keepPhotos),
      onChanged: (bool x) => v.setBool(SettingKeys.keepPhotos, x),
    ),
  ], 'With asking off, every card in Talk still has Edit and Undo.');
}

/// Settings > Reminders. The permission rows and the test button come from
/// [RemindersPort]; when it is not wired in they say so honestly.
class RemindersPaneRows extends ConsumerStatefulWidget {
  const RemindersPaneRows({super.key, required this.v});

  final SettingsValues v;

  @override
  ConsumerState<RemindersPaneRows> createState() => _RemindersPaneRowsState();
}

class _RemindersPaneRowsState extends ConsumerState<RemindersPaneRows> {
  bool? _exact;
  bool _busy = false;

  RemindersPort get _port => ref.read(remindersPortProvider);

  @override
  void initState() {
    super.initState();
    _loadExact();
  }

  Future<void> _loadExact() async {
    final bool? e = await _port.exactAlarmsAllowed();
    if (mounted) setState(() => _exact = e);
  }

  Future<void> _allow() async {
    if (_busy) return;
    setState(() => _busy = true);
    final RemindersPort port = _port;
    try {
      final NotificationAccess current =
          ref.read(notificationAccessProvider).value ??
          NotificationAccess.unknown;
      if (current == NotificationAccess.permanentlyDenied) {
        await port.openSettings();
      } else {
        final NotificationAccess now = await port.requestNotifications();
        // Android no longer shows its question after two refusals.
        if (now == NotificationAccess.permanentlyDenied) {
          await port.openSettings();
        }
      }
    } catch (_) {
      // The row stays, so the user can try again.
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ref.invalidate(notificationAccessProvider);
  }

  Future<void> _askExact() async {
    setState(() => _busy = true);
    await _port.requestExactAlarms();
    if (!mounted) return;
    setState(() => _busy = false);
    _loadExact();
  }

  @override
  Widget build(BuildContext context) {
    final SettingsValues v = widget.v;
    final NotificationAccess? access = ref
        .watch(notificationAccessProvider)
        .value;
    final bool notificationsOff =
        access == NotificationAccess.denied ||
        access == NotificationAccess.permanentlyDenied;
    final bool notificationsKnown = access != null;
    final bool quiet = v.boolOf(SettingKeys.quietHours);
    final List<Widget> rows = <Widget>[
      if (notificationsOff)
        SettingsActionRow(
          label: 'Notifications are off',
          sub: "I can't ring until your phone allows it",
          cta: 'Allow',
          onTap: _busy ? null : _allow,
        ),
      SettingsStepperRow(
        label: 'If you give no time',
        value: settingsClock(
          v.intOf(SettingKeys.defaultReminderMinutes, fallback: 540),
        ),
        onDecrease: () => v.setInt(
          SettingKeys.defaultReminderMinutes,
          (v.intOf(SettingKeys.defaultReminderMinutes, fallback: 540) -
                  30 +
                  1440) %
              1440,
        ),
        onIncrease: () => v.setInt(
          SettingKeys.defaultReminderMinutes,
          (v.intOf(SettingKeys.defaultReminderMinutes, fallback: 540) + 30) %
              1440,
        ),
      ),
      SettingsLeadRow(
        label: 'Remind me this early',
        minutes: v.intOf(SettingKeys.reminderLeadMinutes, fallback: 10),
        onChanged: (int m) => v.setInt(SettingKeys.reminderLeadMinutes, m),
      ),
      SettingsPickRow<int>(
        label: 'Snooze for',
        options: const <AuroraSegmentedOption<int>>[
          AuroraSegmentedOption<int>(value: 5, label: '5 min'),
          AuroraSegmentedOption<int>(value: 10, label: '10 min'),
          AuroraSegmentedOption<int>(value: 30, label: '30 min'),
          AuroraSegmentedOption<int>(value: 60, label: '1 hour'),
        ],
        selected: v.intOf(SettingKeys.snoozeMinutes, fallback: 10),
        onSelected: (int m) => v.setInt(SettingKeys.snoozeMinutes, m),
      ),
      SettingsSwitchRow(
        label: 'Quiet hours',
        sub: 'Hold reminders overnight',
        value: quiet,
        onChanged: (bool x) => v.setBool(SettingKeys.quietHours, x),
      ),
      if (quiet) ...<Widget>[
        SettingsStepperRow(
          label: 'From',
          value: settingsClock(
            v.intOf(SettingKeys.quietFromMinutes, fallback: 1320),
          ),
          onDecrease: () => v.setInt(
            SettingKeys.quietFromMinutes,
            (v.intOf(SettingKeys.quietFromMinutes, fallback: 1320) -
                    30 +
                    1440) %
                1440,
          ),
          onIncrease: () => v.setInt(
            SettingKeys.quietFromMinutes,
            (v.intOf(SettingKeys.quietFromMinutes, fallback: 1320) + 30) % 1440,
          ),
        ),
        SettingsStepperRow(
          label: 'Until',
          value: settingsClock(
            v.intOf(SettingKeys.quietToMinutes, fallback: 420),
          ),
          onDecrease: () => v.setInt(
            SettingKeys.quietToMinutes,
            (v.intOf(SettingKeys.quietToMinutes, fallback: 420) - 30 + 1440) %
                1440,
          ),
          onIncrease: () => v.setInt(
            SettingKeys.quietToMinutes,
            (v.intOf(SettingKeys.quietToMinutes, fallback: 420) + 30) % 1440,
          ),
        ),
      ],
      if (notificationsKnown && !notificationsOff)
        SettingsActionRow(
          label: 'Notifications',
          sub: 'On',
          cta: 'Open settings',
          onTap: _busy
              ? null
              : () {
                  _port.openSettings().then((_) {
                    if (mounted) ref.invalidate(notificationAccessProvider);
                  });
                },
        ),
      if (_exact != null)
        SettingsActionRow(
          label: 'Exact alarms',
          sub: _exact == true ? 'On' : 'Off, reminders may be late',
          cta: _exact == true ? 'Open settings' : 'Allow',
          onTap: _busy
              ? null
              : () {
                  if (_exact == true) {
                    _port.openSettings().then((_) => _loadExact());
                  } else {
                    _askExact();
                  }
                },
        ),
      SettingsActionRow(
        label: 'Test it',
        sub: 'Rings in 1 minute, also with Aurora closed',
        cta: 'Send one',
        onTap: _busy
            ? null
            : () async {
                setState(() => _busy = true);
                final ScaffoldMessengerState messenger = ScaffoldMessenger.of(
                  context,
                );
                NotificationAccess access = await _port.notificationAccess();
                if (access == NotificationAccess.denied) {
                  access = await _port.requestNotifications();
                }
                final bool off =
                    access == NotificationAccess.denied ||
                    access == NotificationAccess.permanentlyDenied;
                final bool ok = !off && await _port.testReminder();
                if (!mounted) return;
                setState(() => _busy = false);
                ref.invalidate(notificationAccessProvider);
                showSettingsToast(
                  messenger,
                  off
                      ? 'Turn notifications on first.'
                      : ok
                      ? 'It rings in 1 minute. You can close Aurora.'
                      : "Couldn't set a test reminder. Try again.",
                );
              },
      ),
    ];
    return SettingsRowsCard(children: rows);
  }
}
