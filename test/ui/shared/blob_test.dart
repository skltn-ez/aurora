import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _blobHost({
  required ValueNotifier<int> index,
  required bool reduceMotion,
}) {
  return MediaQuery(
    data: MediaQueryData(
      size: const Size(400, 48),
      disableAnimations: reduceMotion,
    ),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          height: 48,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: ValueListenableBuilder<int>(
                  valueListenable: index,
                  builder: (BuildContext context, int selected, Widget? child) {
                    return AuroraStretchBlob(
                      count: 4,
                      selectedIndex: selected,
                      inset: 2,
                      color: const Color(0xFFFFFFFF),
                      radius: 999,
                    );
                  },
                ),
              ),
              Row(
                children: <Widget>[
                  for (int i = 0; i < 4; i++)
                    Expanded(
                      child: GestureDetector(
                        key: ValueKey<String>('blob-cell-$i'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => index.value = i,
                        child: const SizedBox.expand(),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Rect _blobRect(WidgetTester tester) {
  return tester.getRect(find.byKey(AuroraStretchBlob.blobKey));
}

void main() {
  // Cell width for a 400 px host with inset 2 and 4 cells: (400 - 4) / 4 = 99.
  const double cell = 99;

  testWidgets('blob edges at start, middle and end when moving right', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<int> index = ValueNotifier<int>(0);
    addTearDown(index.dispose);
    await tester.pumpWidget(_blobHost(index: index, reduceMotion: false));

    Rect rect = _blobRect(tester);
    expect(rect.left, closeTo(2, 0.01));
    expect(rect.right, closeTo(101, 0.01));

    await tester.tap(find.byKey(const ValueKey<String>('blob-cell-2')));
    await tester.pump();
    rect = _blobRect(tester);
    expect(rect.left, closeTo(2, 0.01));
    expect(rect.right, closeTo(101, 0.01));

    // Halfway through the fast leading edge (100 ms of 200 ms).
    await tester.pump(const Duration(milliseconds: 100));
    rect = _blobRect(tester);
    final double targetLeft = 2 + cell * 2;
    final double targetRight = 2 + cell * 3;
    final double leftProgress = (rect.left - 2) / (targetLeft - 2);
    final double rightProgress = (rect.right - 101) / (targetRight - 101);
    expect(rightProgress, greaterThan(0.8));
    expect(leftProgress, greaterThan(0));
    expect(
      rightProgress,
      greaterThan(leftProgress),
      reason: 'the leading edge moves ahead of the trailing edge',
    );

    // Leading edge finished at 200 ms; trailing edge is still catching up.
    await tester.pump(const Duration(milliseconds: 100));
    rect = _blobRect(tester);
    expect(rect.right, closeTo(targetRight, 0.01));
    expect(rect.left, lessThan(targetLeft));
    expect(rect.left, greaterThan(2));

    // Trailing edge finishes at 480 ms.
    await tester.pump(const Duration(milliseconds: 280));
    rect = _blobRect(tester);
    expect(rect.left, closeTo(targetLeft, 0.01));
    expect(rect.right, closeTo(targetRight, 0.01));
  });

  testWidgets('blob edges at start, middle and end when moving left', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<int> index = ValueNotifier<int>(2);
    addTearDown(index.dispose);
    await tester.pumpWidget(_blobHost(index: index, reduceMotion: false));

    const double startLeft = 2 + cell * 2;
    const double startRight = 2 + cell * 3;
    const double targetLeft = 2;
    const double targetRight = 2 + cell;
    Rect rect = _blobRect(tester);
    expect(rect.left, closeTo(startLeft, 0.01));
    expect(rect.right, closeTo(startRight, 0.01));

    await tester.tap(find.byKey(const ValueKey<String>('blob-cell-0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    rect = _blobRect(tester);
    final double leftProgress =
        (startLeft - rect.left) / (startLeft - targetLeft);
    final double rightProgress =
        (startRight - rect.right) / (startRight - targetRight);
    expect(leftProgress, greaterThan(0.8));
    expect(rightProgress, greaterThan(0));
    expect(
      leftProgress,
      greaterThan(rightProgress),
      reason: 'moving left makes the left edge lead and the right edge trail',
    );

    await tester.pump(const Duration(milliseconds: 100));
    rect = _blobRect(tester);
    expect(rect.left, closeTo(targetLeft, 0.01));
    expect(rect.right, greaterThan(targetRight));

    await tester.pump(const Duration(milliseconds: 280));
    rect = _blobRect(tester);
    expect(rect.left, closeTo(targetLeft, 0.01));
    expect(rect.right, closeTo(targetRight, 0.01));
  });

  testWidgets('a new tap mid-animation continues from the current edges', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<int> index = ValueNotifier<int>(0);
    addTearDown(index.dispose);
    await tester.pumpWidget(_blobHost(index: index, reduceMotion: false));

    await tester.tap(find.byKey(const ValueKey<String>('blob-cell-3')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final Rect beforeRetap = _blobRect(tester);
    expect(beforeRetap.left, greaterThan(2));
    expect(beforeRetap.left, lessThan(2 + cell * 3));
    expect(beforeRetap.right, greaterThan(2 + cell * 3));

    // Retarget to index 1 while index 3 is still animating.
    await tester.tap(find.byKey(const ValueKey<String>('blob-cell-1')));
    await tester.pump();
    final Rect immediatelyAfter = _blobRect(tester);
    expect(immediatelyAfter.left, closeTo(beforeRetap.left, 0.05));
    expect(immediatelyAfter.right, closeTo(beforeRetap.right, 0.05));

    // New target is index 1 (left 101, right 200), moving left.
    await tester.pump(const Duration(milliseconds: 100));
    final Rect mid = _blobRect(tester);
    expect(mid.left, lessThan(beforeRetap.left));
    expect(mid.left, greaterThan(101));
    expect(mid.right, lessThan(beforeRetap.right));
    expect(mid.right, greaterThan(200));
    final double leftProgress =
        (beforeRetap.left - mid.left) / (beforeRetap.left - (2 + cell));
    final double rightProgress =
        (beforeRetap.right - mid.right) / (beforeRetap.right - (2 + cell * 2));
    expect(leftProgress, greaterThan(rightProgress));

    await tester.pump(const Duration(milliseconds: 100));
    final Rect afterLead = _blobRect(tester);
    expect(afterLead.left, closeTo(2 + cell, 0.01));
    expect(afterLead.right, greaterThan(2 + cell * 2));

    await tester.pump(const Duration(milliseconds: 280));
    final Rect end = _blobRect(tester);
    expect(end.left, closeTo(2 + cell, 0.01));
    expect(end.right, closeTo(2 + cell * 2, 0.01));
  });

  testWidgets('reduced motion jumps the blob straight to the tapped cell', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<int> index = ValueNotifier<int>(0);
    addTearDown(index.dispose);
    await tester.pumpWidget(_blobHost(index: index, reduceMotion: true));

    await tester.tap(find.byKey(const ValueKey<String>('blob-cell-2')));
    await tester.pump();
    final Rect rect = _blobRect(tester);
    expect(rect.left, closeTo(2 + cell * 2, 0.01));
    expect(rect.right, closeTo(2 + cell * 3, 0.01));
  });

  testWidgets('page switcher slides in from the tapped side', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<int> index = ValueNotifier<int>(0);
    addTearDown(index.dispose);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          disableAnimations: false,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ValueListenableBuilder<int>(
            valueListenable: index,
            builder: (BuildContext context, int selected, Widget? child) {
              return AuroraPageSwitcher(
                index: selected,
                itemBuilder: (BuildContext context, int i) =>
                    Center(child: Text('Page $i')),
              );
            },
          ),
        ),
      ),
    );
    expect(find.text('Page 0'), findsOneWidget);

    index.value = 2;
    await tester.pump();
    expect(find.text('Page 2'), findsOneWidget);
    // The new page starts shifted to the right (the tapped side) and fades in.
    Offset offset =
        tester.getCenter(find.text('Page 2')) -
        tester.getCenter(find.byType(AuroraPageSwitcher));
    expect(offset.dx, greaterThan(0));

    await tester.pump(const Duration(milliseconds: 190));
    final Offset mid =
        tester.getCenter(find.text('Page 2')) -
        tester.getCenter(find.byType(AuroraPageSwitcher));
    expect(mid.dx, greaterThan(0));
    expect(mid.dx, lessThan(offset.dx));

    await tester.pump(const Duration(milliseconds: 190));
    final Offset end =
        tester.getCenter(find.text('Page 2')) -
        tester.getCenter(find.byType(AuroraPageSwitcher));
    expect(end.dx, closeTo(0, 0.5));
  });

  testWidgets('reduced motion page switch has no slide or fade', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<int> index = ValueNotifier<int>(0);
    addTearDown(index.dispose);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          disableAnimations: true,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ValueListenableBuilder<int>(
            valueListenable: index,
            builder: (BuildContext context, int selected, Widget? child) {
              return AuroraPageSwitcher(
                index: selected,
                itemBuilder: (BuildContext context, int i) =>
                    Center(child: Text('Page $i')),
              );
            },
          ),
        ),
      ),
    );

    index.value = 3;
    await tester.pump();
    expect(find.text('Page 3'), findsOneWidget);
    expect(find.byType(Transform), findsNothing);
    expect(find.byType(Opacity), findsNothing);
  });
}
