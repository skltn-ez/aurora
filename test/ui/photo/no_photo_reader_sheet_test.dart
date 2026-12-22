import 'package:aurora/ui/photo/no_photo_reader_sheet.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _title = "I can't read photos yet";
const String _foodSub =
    "Reading a photo needs an AI service. Add a key for one, or tell me what "
    "you ate and I'll count what I know.";
const String _moneySub =
    'Reading a receipt needs an AI service. Add a key for one, or type the '
    'expense in.';

class _Harness {
  _Harness(this.from);

  final NoPhotoReaderFrom from;
  final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
  int addKeyCalls = 0;
  int otherCalls = 0;
  bool? couldGoBackInAddKey;
  bool? couldGoBackInOther;

  Widget app({Brightness brightness = Brightness.light, double scale = 1}) {
    return MaterialApp(
      navigatorKey: navigator,
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        );
      },
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => Center(
            child: TextButton(
              onPressed: () => showNoPhotoReaderSheet(
                context,
                from: from,
                onAddKey: () {
                  addKeyCalls++;
                  couldGoBackInAddKey = navigator.currentState?.canPop();
                },
                onOther: () {
                  otherCalls++;
                  couldGoBackInOther = navigator.currentState?.canPop();
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }
}

Future<_Harness> _open(
  WidgetTester tester, {
  NoPhotoReaderFrom from = NoPhotoReaderFrom.food,
  Brightness brightness = Brightness.light,
  double scale = 1,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final _Harness harness = _Harness(from);
  await tester.pumpWidget(harness.app(brightness: brightness, scale: scale));
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return harness;
}

Finder get _scroller => find.descendant(
  of: find.byType(AuroraBottomSheet),
  matching: find.byType(SingleChildScrollView),
);

void main() {
  testWidgets('food shows the design words in light', (
    WidgetTester tester,
  ) async {
    await _open(tester);

    expect(find.text(_title), findsOneWidget);
    expect(find.text(_foodSub), findsOneWidget);
    expect(find.text('Add a key'), findsOneWidget);
    expect(find.text('Say what you ate'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.byType(AuroraBottomSheet), findsOneWidget);
    expect(
      tester
          .widget<AuroraBottomSheet>(find.byType(AuroraBottomSheet))
          .semanticLabel,
      _title,
    );
    final AuroraIconButton close = tester.widget<AuroraIconButton>(
      find.byType(AuroraIconButton),
    );
    expect(close.semanticLabel, 'Close');
    expect(tester.takeException(), isNull);
  });

  testWidgets('money shows the design words in dark', (
    WidgetTester tester,
  ) async {
    await _open(
      tester,
      from: NoPhotoReaderFrom.money,
      brightness: Brightness.dark,
    );

    expect(find.text(_title), findsOneWidget);
    expect(find.text(_moneySub), findsOneWidget);
    expect(find.text('Add a key'), findsOneWidget);
    expect(find.text('Type it in'), findsOneWidget);
    expect(find.text('Say what you ate'), findsNothing);
    final AuroraIconButton close = tester.widget<AuroraIconButton>(
      find.byType(AuroraIconButton),
    );
    expect(close.semanticLabel, 'Close');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Close closes the sheet and runs no callback', (
    WidgetTester tester,
  ) async {
    final _Harness harness = await _open(tester);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(find.text(_title), findsNothing);
    expect(harness.addKeyCalls, 0);
    expect(harness.otherCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Add a key closes first, then runs once on a fast double tap', (
    WidgetTester tester,
  ) async {
    final _Harness harness = await _open(tester);

    final Finder add = find.text('Add a key');
    await tester.tap(add);
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(harness.addKeyCalls, 1);
    expect(harness.otherCalls, 0);
    // The sheet had already gone when the callback ran.
    expect(harness.couldGoBackInAddKey, isFalse);
    expect(find.text(_title), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the food side button closes first and runs once', (
    WidgetTester tester,
  ) async {
    final _Harness harness = await _open(tester);

    final Finder other = find.text('Say what you ate');
    await tester.tap(other);
    await tester.tap(other);
    await tester.pumpAndSettle();

    expect(harness.otherCalls, 1);
    expect(harness.addKeyCalls, 0);
    expect(harness.couldGoBackInOther, isFalse);
    expect(find.text(_title), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the money side button closes first and runs once', (
    WidgetTester tester,
  ) async {
    final _Harness harness = await _open(tester, from: NoPhotoReaderFrom.money);

    final Finder other = find.text('Type it in');
    await tester.tap(other);
    await tester.tap(other);
    await tester.pumpAndSettle();

    expect(harness.otherCalls, 1);
    expect(harness.addKeyCalls, 0);
    expect(harness.couldGoBackInOther, isFalse);
    expect(find.text(_title), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    for (final NoPhotoReaderFrom from in NoPhotoReaderFrom.values) {
      testWidgets(
        'fits 360 px at 200% text: ${from.name} in ${brightness.name}',
        (WidgetTester tester) async {
          await _open(
            tester,
            from: from,
            brightness: brightness,
            scale: 2,
            size: const Size(360, 800),
          );

          expect(find.text(_title), findsOneWidget);
          expect(
            find.text(from == NoPhotoReaderFrom.money ? _moneySub : _foodSub),
            findsOneWidget,
          );
          expect(find.text('Add a key'), findsOneWidget);
          expect(_scroller, findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('scrolls in a short window at 200% text', (
    WidgetTester tester,
  ) async {
    await _open(tester, scale: 2, size: const Size(360, 420));

    // The words are taller than the sheet here, so it has to scroll.
    final Finder scrollable = find.descendant(
      of: _scroller,
      matching: find.byType(Scrollable),
    );
    expect(scrollable, findsOneWidget);
    final ScrollableState state = tester.state<ScrollableState>(scrollable);
    expect(state.position.maxScrollExtent, greaterThan(0));

    final double before = tester.getCenter(find.text('Add a key')).dy;
    state.position.jumpTo(state.position.maxScrollExtent);
    await tester.pump();

    final double after = tester.getCenter(find.text('Add a key')).dy;
    expect(after, lessThan(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sheet closes from a short window too', (
    WidgetTester tester,
  ) async {
    final _Harness harness = await _open(
      tester,
      scale: 2,
      size: const Size(360, 420),
    );

    await tester.ensureVisible(find.text('Add a key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a key'));
    await tester.pumpAndSettle();

    expect(harness.addKeyCalls, 1);
    expect(find.text(_title), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
