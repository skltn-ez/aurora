import 'dart:io';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/barcode/barcode.dart';
import 'package:aurora/ui/food/barcode/barcode_providers.dart';
import 'package:aurora/ui/food/barcode/barcode_scan_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import 'barcode_fakes.dart';

const String _code = '4006381333931';

FoodProduct _sample({
  double? kcal100 = 500,
  double? kcalServing = 150,
  double? proteinServing = 2,
  double? carbsServing = 15,
  double? fatServing = 6,
  bool with100 = true,
}) => FoodProduct(
  code: _code,
  name: 'Sample spread',
  brand: 'Sample brand',
  packSize: '400 g',
  packGrams: 400,
  unit: 'g',
  servingGrams: 30,
  per100: with100
      ? Nutriments(kcal: kcal100, proteinG: 5, carbsG: 50, fatG: 20)
      : null,
  perServing: Nutriments(
    kcal: kcalServing,
    proteinG: proteinServing,
    carbsG: carbsServing,
    fatG: fatServing,
  ),
);

class _Scan {
  _Scan(this.env, this.camera, this.permissions, this.lookup);

  final Env env;
  final FakeBarcodeCamera camera;
  final FakeBarcodePermissions permissions;
  final FakeBarcodeLookup lookup;
  int closes = 0;

  Widget app({
    Key? key,
    Brightness brightness = Brightness.light,
    double scale = 1,
  }) => ProviderScope(
    key: key,
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      barcodeCameraProvider.overrideWithValue(camera),
      barcodePermissionsProvider.overrideWithValue(permissions),
      barcodeLookupProvider.overrideWithValue(lookup),
      appVersionProvider.overrideWith((Ref ref) async => '9.9.9'),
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
      home: Scaffold(body: BarcodeScanPage(onClose: () => closes++)),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 60));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<_Scan> _pump(
  WidgetTester tester, {
  CameraAccess access = CameraAccess.granted,
  CameraAccess? afterRequest,
  BarcodeLookupResult? answer,
  DateTime? now,
  Brightness brightness = Brightness.light,
  double scale = 1,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env(now: now);
  addTearDown(env.close);
  final FakeBarcodeCamera camera = FakeBarcodeCamera();
  final FakeBarcodePermissions permissions = FakeBarcodePermissions(
    access,
    afterRequest: afterRequest,
  );
  final FakeBarcodeLookup lookup = FakeBarcodeLookup(
    (_) => answer ?? BarcodeFound(_sample()),
  );
  final _Scan scan = _Scan(env, camera, permissions, lookup);
  await tester.pumpWidget(scan.app(brightness: brightness, scale: scale));
  await _settle(tester);
  return scan;
}

void main() {
  // The real font, so the 320 px checks measure the shipped layout.
  setUpAll(() async {
    final Uint8List bytes = File('assets/fonts/AlbertSans.ttf')
        .readAsBytesSync();
    await (FontLoader(
      'Albert Sans',
    )..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)))).load();
  });

  testWidgets('camera starts and offers torch and typing', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester);

    expect(scan.camera.starts, 1);
    expect(find.text('Point at the barcode'), findsOneWidget);
    expect(find.text('Type the number'), findsOneWidget);
    expect(find.bySemanticsLabel('Turn the torch on'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Turn the torch on'));
    await tester.pump();
    expect(scan.camera.torch, isTrue);
    expect(find.bySemanticsLabel('Turn the torch off'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the first good read is handled once and stops the camera', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester);

    scan.camera.emit(_code);
    scan.camera.emit(_code);
    await _settle(tester);

    expect(scan.lookup.calls, 1);
    expect(scan.camera.stopped, isTrue);
    expect(find.text('Sample spread'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a wrong check digit is ignored and scanning continues', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester);

    scan.camera.emit('4006381333932');
    await tester.pump();
    expect(scan.lookup.calls, 0);

    scan.camera.emit(_code);
    await _settle(tester);
    expect(scan.lookup.calls, 1);
    expect(find.text('Sample spread'), findsOneWidget);
  });

  testWidgets('no permission explains, asks, and offers typing', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(
      tester,
      access: CameraAccess.denied,
      afterRequest: CameraAccess.denied,
    );

    expect(
      find.text('Aurora needs the camera to read a barcode.'),
      findsOneWidget,
    );
    expect(find.text('Allow camera'), findsOneWidget);
    expect(find.text('Type the number'), findsOneWidget);
    expect(scan.camera.starts, 0);

    await tester.tap(find.text('Allow camera'));
    await _settle(tester);
    expect(scan.permissions.requests, 1);
    expect(find.text('Allow camera'), findsOneWidget);
    expect(scan.camera.starts, 0);
  });

  testWidgets('refused for good offers Open settings', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(
      tester,
      access: CameraAccess.permanentlyDenied,
    );

    expect(find.text('Open settings'), findsOneWidget);
    expect(find.text('Allow camera'), findsNothing);
    await tester.tap(find.text('Open settings'));
    await _settle(tester);
    expect(scan.permissions.settings, 1);
    expect(find.text('Type the number'), findsOneWidget);
  });

  testWidgets('allowing the camera after the prompt starts it', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(
      tester,
      access: CameraAccess.denied,
      afterRequest: CameraAccess.granted,
    );

    await tester.tap(find.text('Allow camera'));
    await _settle(tester);
    expect(scan.permissions.requests, 1);
    expect(scan.camera.starts, 1);
    expect(find.text('Point at the barcode'), findsOneWidget);
  });

  testWidgets('background and closing stop the camera', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester);
    expect(scan.camera.starts, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(scan.camera.stopped, isTrue);
    final int stops = scan.camera.stops;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(tester);
    expect(scan.camera.starts, 2);

    await tester.tap(find.bySemanticsLabel('Back'));
    await _settle(tester);
    expect(scan.closes, 1);
    expect(scan.camera.stops, greaterThan(stops));

    await tester.pumpWidget(const SizedBox());
    expect(scan.camera.stopped, isTrue);
  });

  testWidgets('result sheet shows the chosen amount and adds once with Undo', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester);
    scan.camera.emit(_code);
    await _settle(tester);

    expect(find.text('1 serving (30 g)'), findsOneWidget);
    expect(find.text('100 g'), findsOneWidget);
    expect(find.text('Whole pack'), findsOneWidget);
    expect(find.text('150 kcal'), findsOneWidget);
    expect(find.text('2 g'), findsWidgets);

    final Finder add = find.text('Add');
    await tester.tap(add);
    await tester.tap(add, warnIfMissed: false);
    await _settle(tester);

    final List<Meal> meals = await scan.env.db.select(scan.env.db.meals).get();
    expect(meals.length, 1);
    expect(meals.single.mealType, 'Breakfast');
    final List<MealItem> items = await scan.env.db
        .select(scan.env.db.mealItems)
        .get();
    expect(items.single.name, 'Sample spread, 30 g');
    expect(items.single.kcal, 150);
    expect(items.single.servings, 1);

    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect((await scan.env.db.select(scan.env.db.meals).get()).length, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing calories must be typed before adding', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(
      tester,
      answer: BarcodeFound(
        _sample(
          with100: false,
          kcalServing: null,
          proteinServing: 5,
          carbsServing: null,
          fatServing: null,
        ),
      ),
    );
    scan.camera.emit(_code);
    await _settle(tester);

    expect(find.text('not listed'), findsWidgets);
    await tester.tap(find.text('Add'));
    await _settle(tester);
    expect((await scan.env.db.select(scan.env.db.meals).get()).length, 0);

    await tester.enterText(
      find.bySemanticsLabel('Calories for this amount'),
      '90',
    );
    await tester.pump();
    await tester.tap(find.text('Add'));
    await _settle(tester);

    final List<MealItem> items = await scan.env.db
        .select(scan.env.db.mealItems)
        .get();
    expect(items.single.kcal, 90);
    final List<Meal> meals = await scan.env.db.select(scan.env.db.meals).get();
    expect(meals.single.note, 'Carbs not listed, Fat not listed');
  });

  testWidgets('offline says so and offers typing the number', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester, answer: const BarcodeOffline());
    scan.camera.emit(_code);
    await _settle(tester);

    expect(
      find.text("You're offline. Try again, or type it in."),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.text('Type the number'));
    await _settle(tester);
    expect(
      find.text('The number is printed under the barcode.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a whole can per serving in ml keeps the typed calories', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester, answer: const BarcodeNotFound());
    scan.camera.emit(_code);
    await _settle(tester);
    await tester.tap(find.text('Type it in'));
    await _settle(tester);

    await tester.enterText(find.byType(TextField).at(0), 'Fizzy can');
    await tester.enterText(find.byType(TextField).at(1), '200');
    // The preview shows what a whole-can figure does in the 100 ml column.
    await tester.ensureVisible(find.text('Per 100 ml'));
    await tester.tap(find.text('Per 100 ml'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(5), '330');
    await tester.pump();
    expect(find.text('1 serving (330 ml) is 660 kcal.'), findsOneWidget);

    await tester.ensureVisible(find.text('Per serving'));
    await tester.tap(find.text('Per serving'));
    await tester.pump();
    expect(find.textContaining('is 660 kcal'), findsNothing);
    await tester.ensureVisible(find.text('ml'));
    await tester.tap(find.text('ml'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await _settle(tester);
    await tester.tap(find.text('Add'));
    await _settle(tester);

    final MealItem item =
        (await scan.env.db.select(scan.env.db.mealItems).get()).single;
    expect(item.name, 'Fizzy can, 330 ml');
    expect(item.kcal, 200);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline can go straight to typing the values', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester, answer: const BarcodeOffline());
    scan.camera.emit(_code);
    await _settle(tester);
    await tester.tap(find.text('Type it in'));
    await _settle(tester);
    expect(find.text('Use the values printed on the pack.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Try again looks the same code up again', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester, answer: const BarcodeBusy());
    scan.camera.emit(_code);
    await _settle(tester);
    expect(scan.lookup.calls, 1);

    await tester.tap(find.text('Try again'));
    await _settle(tester);
    expect(scan.lookup.codes, <String>[_code, _code]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the same code is not looked up twice while the app is open', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester);
    scan.camera.emit(_code);
    await _settle(tester);
    expect(scan.lookup.calls, 1);

    await tester.tap(find.byIcon(Icons.close));
    await _settle(tester);
    expect(find.text('Sample spread'), findsNothing);

    scan.camera.emit(_code);
    await _settle(tester);
    expect(scan.lookup.calls, 1);
    expect(find.text('Sample spread'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('not found, typed in, then remembered for the next scan', (
    WidgetTester tester,
  ) async {
    final _Scan scan = await _pump(tester, answer: const BarcodeNotFound());
    scan.camera.emit(_code);
    await _settle(tester);

    expect(find.text("I don't know this one yet."), findsOneWidget);
    await tester.tap(find.text('Type it in'));
    await _settle(tester);

    await tester.enterText(find.byType(TextField).at(0), 'Home spread');
    await tester.enterText(find.byType(TextField).at(1), '120');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await _settle(tester);

    expect(find.text('Home spread'), findsOneWidget);
    expect(find.text('not listed'), findsWidgets);
    // Typed values are the user's own, not the database's.
    expect(find.textContaining('Open Food Facts'), findsNothing);
    expect(
      (await scan.env.db.select(scan.env.db.changeLogs).get()).last.summary,
      'Changed the foods you typed in',
    );

    await tester.tap(find.text('Add'));
    await _settle(tester);
    final List<MealItem> items = await scan.env.db
        .select(scan.env.db.mealItems)
        .get();
    expect(items.single.name, 'Home spread, 1 serving');
    final List<Meal> meals = await scan.env.db.select(scan.env.db.meals).get();
    expect(
      meals.single.note,
      'Protein not listed, Carbs not listed, Fat not listed',
    );

    final _Scan next = _Scan(
      scan.env,
      FakeBarcodeCamera(),
      FakeBarcodePermissions(CameraAccess.granted),
      scan.lookup,
    );
    await tester.pumpWidget(next.app(key: UniqueKey()));
    await _settle(tester);
    next.camera.emit(_code);
    await _settle(tester);

    // The typed product won: the database was not asked again.
    expect(scan.lookup.calls, 1);
    expect(find.text('Home spread'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('scan and result fit at 320px 2x text, ${brightness.name}', (
      WidgetTester tester,
    ) async {
      final _Scan scan = await _pump(
        tester,
        access: CameraAccess.denied,
        brightness: brightness,
        scale: 2,
        size: const Size(320, 640),
      );
      expect(
        find.text('Aurora needs the camera to read a barcode.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      scan.permissions.current = CameraAccess.granted;
      await tester.pumpWidget(
        scan.app(key: UniqueKey(), brightness: brightness, scale: 2),
      );
      await _settle(tester);
      scan.camera.emit(_code);
      await _settle(tester);
      expect(find.text('Sample spread'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
