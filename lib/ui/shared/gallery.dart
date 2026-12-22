import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import 'aurora_theme.dart';
import 'widgets/bar_chart.dart';
import 'widgets/bottom_sheet.dart';
import 'widgets/card.dart';
import 'widgets/chip.dart';
import 'widgets/dock.dart';
import 'widgets/dots.dart';
import 'widgets/empty_state.dart';
import 'widgets/icon_button.dart';
import 'widgets/meal_bar.dart';
import 'widgets/page_switcher.dart';
import 'widgets/pill_button.dart';
import 'widgets/progress_bar.dart';
import 'widgets/script_title.dart';
import 'widgets/segmented_control.dart';
import 'widgets/segmented_options.dart';
import 'widgets/stepper.dart';
import 'widgets/switch.dart';
import 'widgets/text_field.dart';
import 'widgets/toast.dart';

/// A debug-only gallery of every shared part.
///
/// The app's router should only expose this page when [kDebugMode] is true.
class AuroraGalleryPage extends StatefulWidget {
  const AuroraGalleryPage({super.key, this.initialTab = 0})
    : assert(kDebugMode, 'AuroraGalleryPage is only available in debug builds');

  final int initialTab;

  @override
  State<AuroraGalleryPage> createState() => _AuroraGalleryPageState();
}

class _AuroraGalleryPageState extends State<AuroraGalleryPage> {
  late int _tab;
  int _metricIndex = 0;
  int _dotIndex = 1;
  bool _suggestions = true;
  bool _foodTips = false;
  int _glasses = 8;
  String _lead = '30 min';
  int _selectedBar = 5;
  final TextEditingController _nameController = TextEditingController();

  static const List<String> _metrics = <String>[
    'Tasks',
    'Habits',
    'Calories',
    'Money',
  ];
  static const List<String> _leads = <String>[
    'On time',
    '10 min',
    '30 min',
    '1 hour',
  ];
  static const List<String> _days = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 3);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _openDemoSheet() {
    showAuroraBottomSheet<void>(
      context: context,
      semanticLabel: 'Demo bottom sheet',
      builder: (BuildContext sheetContext) {
        final AuroraTheme theme = AuroraTheme.of(sheetContext);
        String lead = '30 min';
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Edit task',
                        style: theme.text.title24.copyWith(color: theme.ink),
                      ),
                    ),
                    AuroraIconButton(
                      icon: const Icon(Icons.close),
                      semanticLabel: 'Close',
                      backgroundColor: theme.soft,
                      onPressed: () => Navigator.of(sheetContext).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                AuroraTextField(
                  hintText: 'Task name',
                  semanticLabel: 'Task name',
                  style: theme.text.input24Semi,
                ),
                const SizedBox(height: 16),
                Text(
                  'Remind me this early',
                  style: theme.text.body15.copyWith(color: theme.mute),
                ),
                const SizedBox(height: 8),
                AuroraSegmentedOptions<String>(
                  options: <AuroraSegmentedOption<String>>[
                    for (final String lead in _leads)
                      AuroraSegmentedOption<String>(value: lead, label: lead),
                  ],
                  selected: lead,
                  wrap: true,
                  onSelected: (String value) {
                    setSheetState(() => lead = value);
                  },
                ),
                const SizedBox(height: 16),
                AuroraPillButton(
                  label: 'Done',
                  expanded: true,
                  onPressed: () => Navigator.of(sheetContext).pop(),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) {
      return const SizedBox.shrink();
    }
    final AuroraTheme theme = AuroraTheme.of(context);
    final double bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: theme.ground,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: AuroraPageSwitcher(
              index: _tab,
              itemBuilder: (BuildContext context, int index) {
                switch (index) {
                  case 0:
                    return _todayTab(context);
                  case 1:
                    return _foodTab(context);
                  case 2:
                    return _moneyTab(context);
                  default:
                    return _insightsTab(context);
                }
              },
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 26 + bottomInset,
            child: AuroraDock(
              selectedIndex: _tab,
              onTabSelected: (int i) => setState(() => _tab = i),
              onTalk: _openDemoSheet,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pageShell(BuildContext context, List<Widget> children) {
    final double topInset = MediaQuery.paddingOf(context).top;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 36 + topInset, 16, 128),
      children: <Widget>[
        for (int i = 0; i < children.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 14),
          children[i],
        ],
      ],
    );
  }

  Widget _section({
    required BuildContext context,
    required String title,
    required Widget child,
  }) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return AuroraCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(title, style: theme.text.title18.copyWith(color: theme.ink)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _todayTab(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return _pageShell(context, <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AuroraScriptTitle('Aurora', style: theme.text.script38),
          const SizedBox(height: 4),
          Text(
            'Theme and shared parts',
            style: theme.text.body15.copyWith(color: theme.mute),
          ),
        ],
      ),
      _section(
        context: context,
        title: 'Script title',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            AuroraScriptTitle('Aurora', style: theme.text.script50),
            AuroraScriptTitle('Welcome', style: theme.text.script44),
            AuroraScriptTitle('Today', style: theme.text.script38),
            AuroraScriptTitle('Settings', style: theme.text.script34),
          ],
        ),
      ),
      _section(
        context: context,
        title: 'Pill buttons',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            AuroraPillButton(label: 'Primary', onPressed: () {}),
            AuroraPillButton(
              label: 'Soft',
              kind: AuroraPillButtonKind.soft,
              onPressed: () {},
            ),
            AuroraPillButton(
              label: 'Delete',
              kind: AuroraPillButtonKind.danger,
              onPressed: () {},
            ),
            const AuroraPillButton(
              label: 'Disabled',
              kind: AuroraPillButtonKind.disabled,
            ),
          ],
        ),
      ),
      _section(
        context: context,
        title: 'Round icon buttons',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            AuroraIconButton(
              icon: const Icon(Icons.add),
              semanticLabel: 'Add',
              onPressed: () {},
            ),
            AuroraIconButton(
              icon: const Icon(Icons.settings_outlined),
              semanticLabel: 'Settings',
              backgroundColor: theme.card,
              onPressed: () {},
            ),
            AuroraIconButton(
              icon: const Icon(Icons.camera_alt_outlined),
              semanticLabel: 'Take a photo',
              backgroundColor: theme.pill,
              foregroundColor: theme.onpill,
              onPressed: () {},
            ),
          ],
        ),
      ),
      _section(
        context: context,
        title: 'Chips',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            AuroraChip(label: 'Try asking', onPressed: () {}),
            AuroraChip(label: 'What is next?', onPressed: () {}),
            AuroraChip(
              label: 'Selected chip',
              selected: true,
              onPressed: () {},
            ),
          ],
        ),
      ),
      _section(
        context: context,
        title: 'Switch',
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Schedule suggestions',
                    style: theme.text.body16.copyWith(color: theme.ink),
                  ),
                ),
                const SizedBox(width: 12),
                AuroraSwitch(
                  value: _suggestions,
                  semanticLabel: 'Schedule suggestions',
                  onChanged: (bool value) =>
                      setState(() => _suggestions = value),
                ),
              ],
            ),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Food tips',
                    style: theme.text.body16.copyWith(color: theme.ink),
                  ),
                ),
                const SizedBox(width: 12),
                AuroraSwitch(
                  value: _foodTips,
                  semanticLabel: 'Food tips',
                  onChanged: (bool value) => setState(() => _foodTips = value),
                ),
              ],
            ),
          ],
        ),
      ),
      _section(
        context: context,
        title: 'Stepper',
        child: Align(
          alignment: Alignment.centerLeft,
          child: AuroraStepper(
            value: '$_glasses glasses',
            semanticLabel: 'glasses',
            onDecrease: () {
              if (_glasses > 0) {
                setState(() => _glasses -= 1);
              }
            },
            onIncrease: () => setState(() => _glasses += 1),
          ),
        ),
      ),
      _section(
        context: context,
        title: 'Text fields',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AuroraTextField(
              controller: _nameController,
              label: 'Your name',
              hintText: 'Your name',
              semanticLabel: 'Your name',
            ),
            const SizedBox(height: 12),
            AuroraTextField(
              hintText: 'Remind me to…',
              semanticLabel: 'Reminder',
              errorText: 'Enter a reminder first',
            ),
            const SizedBox(height: 12),
            AuroraTextField(
              filled: false,
              hintText: 'Task name',
              semanticLabel: 'Task name',
              style: theme.text.input24Semi,
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _foodTab(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return _pageShell(context, <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AuroraScriptTitle('Food', style: theme.text.script38),
          const SizedBox(height: 4),
          Text(
            'Progress, bars and feedback',
            style: theme.text.body15.copyWith(color: theme.mute),
          ),
        ],
      ),
      _section(
        context: context,
        title: 'Progress bar',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AuroraProgressBar(value: 0.62, semanticLabel: 'Protein progress'),
            const SizedBox(height: 10),
            AuroraProgressBar(
              value: 0.4,
              height: 6,
              color: theme.ink,
              semanticLabel: 'Goal progress',
            ),
          ],
        ),
      ),
      _section(
        context: context,
        title: 'Segmented meal bar',
        child: AuroraMealBar(
          semanticLabel: 'Calories by meal',
          segments: <AuroraMealSegment>[
            AuroraMealSegment(
              value: 0.22,
              color: theme.orange,
              semanticLabel: 'Breakfast',
            ),
            AuroraMealSegment(
              value: 0.3,
              color: theme.orange,
              semanticLabel: 'Lunch',
            ),
            AuroraMealSegment(
              value: 0.12,
              color: theme.orange,
              semanticLabel: 'Snack',
            ),
          ],
        ),
      ),
      _section(
        context: context,
        title: 'Dots',
        child: AuroraDots(
          count: 4,
          selectedIndex: _dotIndex,
          semanticLabels: const <String>[
            'Show first',
            'Show second',
            'Show third',
            'Show fourth',
          ],
          onSelected: (int i) => setState(() => _dotIndex = i),
        ),
      ),
      _section(
        context: context,
        title: 'Toast with action',
        child: AuroraToast(
          message: 'Lunch added',
          actionLabel: 'Undo',
          onAction: () {},
        ),
      ),
      AuroraEmptyState(
        icon: const Icon(Icons.inbox_outlined),
        title: 'Nothing here yet',
        message: 'Say something like "remind me to call mum at 6" and it lands on this list.',
        action: AuroraPillButton(label: 'Add something', onPressed: () {}),
      ),
    ]);
  }

  Widget _moneyTab(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return _pageShell(context, <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AuroraScriptTitle('Money', style: theme.text.script38),
          const SizedBox(height: 4),
          Text(
            'Choices and filters',
            style: theme.text.body15.copyWith(color: theme.mute),
          ),
        ],
      ),
      _section(
        context: context,
        title: 'Segmented options',
        child: AuroraSegmentedOptions<String>(
          options: <AuroraSegmentedOption<String>>[
            for (final String lead in _leads)
              AuroraSegmentedOption<String>(value: lead, label: lead),
          ],
          selected: _lead,
          wrap: true,
          onSelected: (String value) => setState(() => _lead = value),
        ),
      ),
      _section(
        context: context,
        title: 'Wrapping chips',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            AuroraChip(
              label: 'Groceries',
              selected: _lead == 'On time',
              onPressed: () => setState(() => _lead = 'On time'),
            ),
            AuroraChip(
              label: 'Bills',
              selected: _lead == '10 min',
              onPressed: () => setState(() => _lead = '10 min'),
            ),
            AuroraChip(
              label: 'Fun',
              selected: _lead == '30 min',
              onPressed: () => setState(() => _lead = '30 min'),
            ),
          ],
        ),
      ),
      _section(
        context: context,
        title: 'Text field with a label',
        child: AuroraTextField(
          label: 'What I call you',
          hintText: 'Your name',
          semanticLabel: 'What I call you',
          style: theme.text.input21Semi,
        ),
      ),
      const AuroraEmptyState(
        title: 'Nothing yet',
        message: 'Try saying "spent 450 on lunch" to add the first entry.',
      ),
    ]);
  }

  Widget _insightsTab(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final List<double> values = <double>[4, 6, 5, 9, 7, 3, 2];
    final List<AuroraBar> bars = <AuroraBar>[
      for (int i = 0; i < _days.length; i++)
        AuroraBar(
          day: _days[i],
          value: values[i],
          valueLabel: i == _selectedBar ? values[i].round().toString() : '',
          color: i == _selectedBar ? theme.actionBlue : theme.rest,
          selected: i == _selectedBar,
          semanticLabel: '${_days[i]}, ${values[i].round()} tasks done',
        ),
    ];
    return _pageShell(context, <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AuroraScriptTitle('Insights', style: theme.text.script38),
          const SizedBox(height: 4),
          Text(
            'The metric picker and bar chart',
            style: theme.text.body15.copyWith(color: theme.mute),
          ),
        ],
      ),
      _section(
        context: context,
        title: 'Segmented control',
        child: AuroraSegmentedControl<String>(
          options: <AuroraSegmentedOption<String>>[
            for (final String metric in _metrics)
              AuroraSegmentedOption<String>(value: metric, label: metric),
          ],
          selected: _metrics[_metricIndex],
          onSelected: (String value) {
            setState(() => _metricIndex = _metrics.indexOf(value));
          },
        ),
      ),
      _section(
        context: context,
        title: 'Bar chart',
        child: AuroraBarChart(
          bars: bars,
          goalValue: 6,
          goalLabel: 'Goal line',
          onBarTap: (int i) => setState(() => _selectedBar = i),
        ),
      ),
      _section(
        context: context,
        title: 'Bottom sheet',
        child: Align(
          alignment: Alignment.centerLeft,
          child: AuroraPillButton(
            label: 'Open bottom sheet',
            onPressed: _openDemoSheet,
          ),
        ),
      ),
      const AuroraEmptyState(
        title: 'No history yet',
        message: 'Your changes will appear here as you use Aurora.',
      ),
    ]);
  }
}
