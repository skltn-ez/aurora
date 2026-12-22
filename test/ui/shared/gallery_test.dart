import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _galleryApp(Brightness brightness) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: brightness == Brightness.dark
        ? AuroraThemeData.dark()
        : AuroraThemeData.light(),
    builder: (BuildContext context, Widget? child) {
      final MediaQueryData mq = MediaQuery.of(context);
      return MediaQuery(
        data: mq.copyWith(textScaler: const TextScaler.linear(2.0)),
        child: child!,
      );
    },
    home: const AuroraGalleryPage(),
  );
}

Future<void> _scrollThroughPage(WidgetTester tester) async {
  final Finder list = find.byType(ListView);
  expect(list, findsOneWidget);
  for (int step = 0; step < 7; step++) {
    await tester.drag(list, const Offset(0, -1400));
    await tester.pump();
  }
  expect(tester.takeException(), isNull);
}

void main() {
  const List<Size> sizes = <Size>[Size(390, 844), Size(320, 640)];
  const List<Brightness> brightnesses = <Brightness>[
    Brightness.light,
    Brightness.dark,
  ];
  const List<String> tabs = <String>['Today', 'Food', 'Money', 'Insights'];

  for (final Brightness brightness in brightnesses) {
    for (final Size size in sizes) {
      testWidgets(
        'gallery ${brightness.name} at ${size.width.toInt()}x${size.height.toInt()} '
        'with 2x text has no overflow',
        (WidgetTester tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(_galleryApp(brightness));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          for (int i = 0; i < tabs.length; i++) {
            if (i > 0) {
              final Finder tab = find.descendant(
                of: find.byType(AuroraDock),
                matching: find.text(tabs[i]),
              );
              expect(tab, findsOneWidget);
              await tester.tap(tab);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }
            await _scrollThroughPage(tester);
          }
        },
      );
    }
  }

  testWidgets('gallery palette follows light and dark theme extension', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_galleryApp(Brightness.light));
    BuildContext context = tester.element(find.byType(AuroraGalleryPage));
    AuroraTheme theme = Theme.of(context).extension<AuroraTheme>()!;
    expect(theme.colors.ground, const Color(0xFFECEDF0));
    expect(theme.colors.card, const Color(0xFFFFFFFF));
    expect(theme.colors.actionBlue, const Color(0xFF1F6BFF));

    await tester.pumpWidget(_galleryApp(Brightness.dark));
    await tester.pumpAndSettle();
    context = tester.element(find.byType(AuroraGalleryPage));
    theme = Theme.of(context).extension<AuroraTheme>()!;
    expect(theme.colors.ground, const Color(0xFF0D0E10));
    expect(theme.colors.card, const Color(0xFF1B1D20));
    expect(theme.colors.switchOff, const Color(0xFF8A919B));
  });

  testWidgets('bottom sheet fits, scrolls at 2x text and drags to close', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AuroraThemeData.light(),
        builder: (BuildContext context, Widget? child) {
          final MediaQueryData mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          );
        },
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) {
              return Center(
                child: AuroraPillButton(
                  label: 'Open sheet',
                  onPressed: () {
                    showAuroraBottomSheet<void>(
                      context: context,
                      semanticLabel: 'Edit task',
                      builder: (BuildContext context) {
                        final AuroraTheme theme = AuroraTheme.of(context);
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Text(
                              'Edit task',
                              style: theme.text.title24.copyWith(
                                color: theme.ink,
                              ),
                            ),
                            const SizedBox(height: 16),
                            AuroraTextField(
                              hintText: 'Task name',
                              semanticLabel: 'Task name',
                            ),
                            for (int i = 0; i < 8; i++) ...<Widget>[
                              const SizedBox(height: 16),
                              AuroraSegmentedOptions<int>(
                                options: <AuroraSegmentedOption<int>>[
                                  const AuroraSegmentedOption<int>(
                                    value: 0,
                                    label: 'On time',
                                  ),
                                  const AuroraSegmentedOption<int>(
                                    value: 1,
                                    label: '30 minutes before',
                                  ),
                                ],
                                selected: i % 2,
                                wrap: true,
                                onSelected: (_) {},
                              ),
                            ],
                            const SizedBox(height: 16),
                            AuroraPillButton(
                              label: 'Done',
                              expanded: true,
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();
    expect(find.byType(AuroraBottomSheet), findsOneWidget);
    expect(find.text('Edit task'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The sheet is scrollable because the content is taller than the sheet.
    final ScrollableState scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));

    // Drag the top strip down to close.
    final Rect sheetRect = tester.getRect(find.byType(AuroraBottomSheet));
    final TestGesture gesture = await tester.startGesture(
      Offset(sheetRect.center.dx, sheetRect.top + 12),
    );
    for (int step = 0; step < 10; step++) {
      await gesture.moveBy(const Offset(0, 12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byType(AuroraBottomSheet), findsNothing);
  });

  testWidgets('reduced motion opens the bottom sheet with no slide', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AuroraThemeData.light(),
        builder: (BuildContext context, Widget? child) {
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          );
        },
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) {
              return Center(
                child: AuroraPillButton(
                  label: 'Open sheet',
                  onPressed: () {
                    showAuroraBottomSheet<void>(
                      context: context,
                      builder: (BuildContext context) => const SizedBox(
                        height: 200,
                        child: Text('Sheet body'),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open sheet'));
    await tester.pump();
    expect(find.byType(AuroraBottomSheet), findsOneWidget);
    final Rect first = tester.getRect(find.byType(AuroraBottomSheet));
    expect(first.bottom, closeTo(844, 0.5));
    expect(first.top, lessThan(844));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getRect(find.byType(AuroraBottomSheet)), first);
  });

  testWidgets('bottom sheet stays above the keyboard', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final ValueNotifier<double> keyboard = ValueNotifier<double>(0);
    addTearDown(keyboard.dispose);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AuroraThemeData.light(),
        builder: (BuildContext context, Widget? child) {
          return ValueListenableBuilder<double>(
            valueListenable: keyboard,
            builder: (BuildContext context, double inset, Widget? child) {
              return MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(viewInsets: EdgeInsets.only(bottom: inset)),
                child: child!,
              );
            },
            child: child,
          );
        },
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) {
              return Center(
                child: AuroraPillButton(
                  label: 'Open sheet',
                  onPressed: () {
                    showAuroraBottomSheet<void>(
                      context: context,
                      builder: (BuildContext context) {
                        return AuroraTextField(
                          autofocus: true,
                          hintText: 'Task name',
                          semanticLabel: 'Task name',
                        );
                      },
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();
    expect(find.byType(AuroraBottomSheet), findsOneWidget);

    keyboard.value = 300;
    await tester.pumpAndSettle();
    final Rect sheetRect = tester.getRect(find.byType(AuroraBottomSheet));
    expect(sheetRect.bottom, lessThanOrEqualTo(844 - 300 + 0.5));
    expect(tester.takeException(), isNull);
  });
}
