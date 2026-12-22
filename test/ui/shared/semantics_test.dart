import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _SwitchHost extends StatefulWidget {
  const _SwitchHost({required this.reduceMotion, this.initial = false});

  final bool reduceMotion;
  final bool initial;

  @override
  State<_SwitchHost> createState() => _SwitchHostState();
}

class _SwitchHostState extends State<_SwitchHost> {
  late bool _value = widget.initial;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQueryData(disableAnimations: widget.reduceMotion),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: AuroraSwitch(
          value: _value,
          semanticLabel: 'Schedule suggestions',
          onChanged: (bool value) => setState(() => _value = value),
        ),
      ),
    );
  }
}

void main() {
  testWidgets('dock exposes labels, buttons, selected tab and mic', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    int tapped = -1;
    int talks = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AuroraThemeData.light(),
        home: Scaffold(
          body: Center(
            child: AuroraDock(
              selectedIndex: 1,
              onTabSelected: (int index) => tapped = index,
              onTalk: () => talks++,
            ),
          ),
        ),
      ),
    );

    final SemanticsNode nav = tester.getSemantics(
      find.bySemanticsLabel('Main'),
    );
    expect(nav.label, 'Main');

    final SemanticsNode today = tester.getSemantics(
      find.bySemanticsLabel('Today'),
    );
    expect(
      today,
      isSemantics(
        label: 'Today',
        isButton: true,
        hasTapAction: true,
        hasSelectedState: true,
        isSelected: false,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );

    final SemanticsNode food = tester.getSemantics(
      find.bySemanticsLabel('Food'),
    );
    expect(
      food,
      isSemantics(
        label: 'Food',
        isButton: true,
        hasTapAction: true,
        hasSelectedState: true,
        isSelected: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );

    final SemanticsNode insights = tester.getSemantics(
      find.bySemanticsLabel('Insights'),
    );
    expect(
      insights,
      isSemantics(label: 'Insights', isButton: true, isSelected: false),
    );

    final SemanticsNode mic = tester.getSemantics(
      find.bySemanticsLabel('Talk to Aurora'),
    );
    expect(
      mic,
      isSemantics(label: 'Talk to Aurora', isButton: true, hasTapAction: true),
    );

    await tester.tap(find.bySemanticsLabel('Money'));
    expect(tapped, 2);
    await tester.tap(find.bySemanticsLabel('Talk to Aurora'));
    expect(talks, 1);
    handle.dispose();
  });

  testWidgets('switch exposes toggled state, label and tap action', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();

    await tester.pumpWidget(
      const _SwitchHost(reduceMotion: false, initial: true),
    );
    SemanticsNode node = tester.getSemantics(
      find.bySemanticsLabel('Schedule suggestions'),
    );
    expect(
      node,
      isSemantics(
        label: 'Schedule suggestions',
        isButton: false,
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );

    await tester.tap(find.byType(AuroraSwitch));
    await tester.pump();
    node = tester.getSemantics(find.bySemanticsLabel('Schedule suggestions'));
    expect(node, isSemantics(label: 'Schedule suggestions', isToggled: false));
    handle.dispose();
  });

  testWidgets('switch changes without sliding under reduced motion', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const _SwitchHost(reduceMotion: true, initial: false),
    );
    AnimatedAlign align = tester.widget<AnimatedAlign>(
      find.byType(AnimatedAlign),
    );
    AnimatedContainer track = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    expect(align.duration, Duration.zero);
    expect(track.duration, Duration.zero);
    expect(align.alignment, Alignment.centerLeft);

    await tester.tap(find.byType(AuroraSwitch));
    await tester.pump();
    align = tester.widget<AnimatedAlign>(find.byType(AnimatedAlign));
    expect(align.alignment, Alignment.centerRight);
    expect(align.duration, Duration.zero);
  });

  testWidgets('switch animates for 200 ms when motion is allowed', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const _SwitchHost(reduceMotion: false, initial: false),
    );
    final AnimatedAlign align = tester.widget<AnimatedAlign>(
      find.byType(AnimatedAlign),
    );
    expect(align.duration, const Duration(milliseconds: 200));
    final AnimatedContainer track = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    expect(track.duration, const Duration(milliseconds: 200));
  });
}
