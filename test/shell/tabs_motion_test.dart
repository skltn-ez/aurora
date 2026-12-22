import 'package:aurora/ui/shared/widgets/page_switcher.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

class _Counter extends StatefulWidget {
  const _Counter({required this.label});
  final String label;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => setState(() => taps++),
      child: Text('${widget.label} $taps'),
    ),
  );
}

void main() {
  testWidgets('keep-alive builds every tab, and keeps each tab state', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final ValueNotifier<int> index = ValueNotifier<int>(0);
    addTearDown(index.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<int>(
            valueListenable: index,
            builder: (BuildContext context, int selected, Widget? child) =>
                AuroraPageSwitcher(
                  index: selected,
                  keepAlive: true,
                  itemCount: 3,
                  itemBuilder: (BuildContext context, int i) =>
                      _Counter(label: 'Tab $i'),
                ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tab 0 0'));
    await tester.pump();
    expect(find.text('Tab 0 1'), findsOneWidget);

    index.value = 1;
    await tester.pumpAndSettle();
    // The hidden tab is built but takes no taps and is not announced.
    expect(find.text('Tab 0 1', skipOffstage: false), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Tab 0 1', skipOffstage: false),
        matching: find.byType(Offstage),
      ),
      findsWidgets,
    );
    expect(find.text('Tab 1 0'), findsOneWidget);

    index.value = 0;
    await tester.pumpAndSettle();
    expect(find.text('Tab 0 1'), findsOneWidget, reason: 'state was kept');
    expect(tester.takeException(), isNull);
  });

  testWidgets('keep-alive slides the new tab in from the tapped side', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final ValueNotifier<int> index = ValueNotifier<int>(0);
    addTearDown(index.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<int>(
            valueListenable: index,
            builder: (BuildContext context, int selected, Widget? child) =>
                AuroraPageSwitcher(
                  index: selected,
                  keepAlive: true,
                  itemCount: 3,
                  itemBuilder: (BuildContext context, int i) =>
                      Center(child: Text('Page $i')),
                ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    index.value = 2;
    await tester.pump();
    final Offset start =
        tester.getCenter(find.text('Page 2')) -
        tester.getCenter(find.byType(AuroraPageSwitcher));
    expect(start.dx, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 400));
    final Offset end =
        tester.getCenter(find.text('Page 2')) -
        tester.getCenter(find.byType(AuroraPageSwitcher));
    expect(end.dx, closeTo(0, 0.5));
  });
}
