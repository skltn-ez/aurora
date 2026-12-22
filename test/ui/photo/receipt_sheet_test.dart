import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/ui/photo/photo_ports.dart';
import 'package:aurora/ui/photo/photo_stages.dart';
import 'package:aurora/ui/photo/receipt_sheet.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import '../talk/fakes.dart';
import 'fakes.dart';

const ReceiptFound _receipt = ReceiptFound(
  merchant: 'Corner shop',
  amountMinor: 71000,
  day: '2025-12-22',
  categoryId: 'groceries',
);

class _Harness {
  _Harness(this.env, this.assistant, this.picker);

  final Env env;
  final FakeAssistant assistant;
  final FakePhotoPicker picker;
  int keys = 0;

  Widget app({Brightness brightness = Brightness.light, double scale = 1}) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
        assistantProvider.overrideWithValue(assistant),
        photoPickerProvider.overrideWithValue(picker),
      ],
      child: MaterialApp(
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
                onPressed: () =>
                    showReceiptSheet(context, onOpenKeys: () => keys++),
                child: const Text('scan'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<_Harness> _pump(
  WidgetTester tester, {
  PhotoReadiness? readiness,
  Brightness brightness = Brightness.light,
  double scale = 1,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env();
  addTearDown(env.close);
  final FakeAssistant assistant = FakeAssistant();
  addTearDown(assistant.close);
  if (readiness != null) assistant.readiness = readiness;
  final FakePhotoPicker picker = FakePhotoPicker();
  final _Harness h = _Harness(env, assistant, picker);
  await tester.pumpWidget(h.app(brightness: brightness, scale: scale));
  await tester.pumpAndSettle();
  await tester.tap(find.text('scan'));
  await tester.pumpAndSettle();
  return h;
}

Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _readDone(WidgetTester tester) async {
  for (int i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 30));
  }
}

void main() {
  testWidgets('reads a receipt, edits amount and category, adds once', (
    WidgetTester tester,
  ) async {
    final _Harness h = await _pump(tester);
    h.picker.camera = fakePhoto();
    h.assistant.photoAnswer = _receipt;

    await tester.tap(find.text('Take a photo'));
    await tester.pump();
    await _readDone(tester);
    await tester.pumpAndSettle();

    expect(find.text('Corner shop'), findsOneWidget);
    expect(find.text('Add Rs 710'), findsOneWidget);

    // Pick a different category chip and change the amount.
    await tester.tap(find.text('Fun'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '12.50');
    await tester.pump();
    expect(find.text('Add Rs 12.50'), findsOneWidget);

    // Double-tap must add exactly once.
    final Finder add = find.text('Add Rs 12.50');
    await tester.tap(add);
    await tester.tap(add);
    await _flush(tester);
    expect(h.assistant.addedReceipts, hasLength(1));
    expect(h.assistant.addedReceipts.single.amountMinor, 1250);
    expect(h.assistant.addedReceipts.single.categoryId, 'fun');

    // Sheet closed; toast offers Undo.
    expect(find.textContaining('Corner shop added'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await _flush(tester);
    expect(h.assistant.undoneAdded, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel while reading returns to the choice', (
    WidgetTester tester,
  ) async {
    final _Harness h = await _pump(tester);
    h.picker.camera = fakePhoto();
    h.assistant.holdPhoto = true;
    await tester.tap(find.text('Take a photo'));
    await tester.pump();
    // The sheet's own header has a Close too: aim at the reading view's.
    await tester.tap(
      find.descendant(
        of: find.byType(PhotoReadingView),
        matching: find.bySemanticsLabel('Close'),
      ),
    );
    await tester.pump();
    await _readDone(tester);
    expect(h.assistant.cancelPhotoCalled, isTrue);
    expect(find.text('Take a photo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('needsKey explains and offers a key', (
    WidgetTester tester,
  ) async {
    final _Harness h = await _pump(tester, readiness: PhotoReadiness.needsKey);
    expect(find.textContaining('AI key'), findsWidgets);
    await tester.tap(find.text('Add a key'));
    await tester.pumpAndSettle();
    expect(h.keys, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline offers Try again', (WidgetTester tester) async {
    final _Harness h = await _pump(tester, readiness: PhotoReadiness.offline);
    h.assistant.readiness = PhotoReadiness.ready;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Take a photo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('receipt sheet fits 360px at 200% text in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      final _Harness h = await _pump(
        tester,
        brightness: brightness,
        scale: 2,
        size: const Size(360, 800),
      );
      h.picker.camera = fakePhoto();
      await tester.ensureVisible(find.text('Take a photo'));
      h.assistant.photoAnswer = const ReceiptFound(
        merchant:
            'दोहोर न interstate को extremely long merchant name '
            'that keeps going',
        amountMinor: 125050,
        day: '2025-12-22',
        categoryId: 'groceries',
      );
      await tester.tap(find.text('Take a photo'));
      await tester.pump();
      await _readDone(tester);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
