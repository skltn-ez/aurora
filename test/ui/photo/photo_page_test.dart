import 'dart:io';

import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/photo/photo_page.dart';
import 'package:aurora/ui/photo/photo_ports.dart';
import 'package:aurora/ui/photo/photo_result.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import '../talk/fakes.dart';
import 'fakes.dart';

const FoodFound _food = FoodFound(
  name: 'Chicken rice bowl',
  parts: <FoodPart>[
    FoodPart(
      name: 'Rice',
      kcal: 205,
      proteinG: 4,
      carbsG: 44,
      fatG: 1,
      amount: '1 cup',
      servings: 1,
    ),
    FoodPart(
      name: 'Chicken',
      kcal: 200,
      proteinG: 30,
      carbsG: 0,
      fatG: 8,
      amount: '150 g',
      servings: 1,
    ),
  ],
);

class _Harness {
  _Harness(this.env, this.assistant, this.picker);

  final Env env;
  final FakeAssistant assistant;
  final FakePhotoPicker picker;
  int closes = 0;
  int keys = 0;
  int talks = 0;
  int added = 0;

  Widget app({
    Brightness brightness = Brightness.light,
    double scale = 1,
    Size? size,
  }) {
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
        home: PhotoPage(
          onClose: () => closes++,
          onOpenKeys: () => keys++,
          onOpenTalk: () => talks++,
          onAdded: () => added++,
        ),
      ),
    );
  }
}

Future<_Harness> _pump(
  WidgetTester tester, {
  DateTime? now,
  Brightness brightness = Brightness.light,
  double scale = 1,
  Size size = const Size(390, 844),
  PhotoReadiness? readiness,
  void Function(_Harness h)? prepare,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env(now: now);
  addTearDown(env.close);
  final FakeAssistant assistant = FakeAssistant();
  addTearDown(assistant.close);
  if (readiness != null) assistant.readiness = readiness;
  final FakePhotoPicker picker = FakePhotoPicker();
  final _Harness h = _Harness(env, assistant, picker);
  prepare?.call(h);
  await tester.pumpWidget(h.app(brightness: brightness, scale: scale));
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

/// The read answer is a future; a few pumps carry it to the result.
Future<void> _readDone(WidgetTester tester) async {
  for (int i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 30));
  }
}

Future<void> _shoot(
  WidgetTester tester,
  FakePhotoPicker picker,
  FakeAssistant assistant, {
  PhotoAnswer? answer,
}) async {
  picker.camera = fakePhoto();
  assistant.photoAnswer = answer ?? _food;
  await tester.ensureVisible(find.text('Take a photo'));
  await tester.tap(find.text('Take a photo'));
  await tester.pump();
  await _readDone(tester);
}

void main() {
  testWidgets('needsKey explains and offers key or typing', (
    WidgetTester tester,
  ) async {
    final _Harness h = await _pump(tester, readiness: PhotoReadiness.needsKey);

    expect(find.text('Reading a photo needs an AI key.'), findsOneWidget);
    expect(find.text('Add a key'), findsOneWidget);
    expect(find.text('Type it instead'), findsOneWidget);

    await tester.tap(find.text('Add a key'));
    await tester.pump();
    expect(h.keys, 1);
    expect(h.closes, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline offers Try again', (WidgetTester tester) async {
    final _Harness h = await _pump(tester, readiness: PhotoReadiness.offline);
    h.assistant.readiness = PhotoReadiness.ready;

    expect(find.textContaining('offline'), findsWidgets);
    expect(find.text('Try again'), findsOneWidget);
    final int calls = h.assistant.readinessCalls;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(h.assistant.readinessCalls, greaterThan(calls));
    expect(tester.takeException(), isNull);
  });

  testWidgets('read food, fix servings, pick a slot and add once', (
    WidgetTester tester,
  ) async {
    // 13:00 -> lunch.
    final _Harness h = await _pump(tester, now: DateTime.utc(2025, 12, 22, 13));
    await _shoot(tester, h.picker, h.assistant);

    expect(find.text('Chicken rice bowl'), findsOneWidget);
    expect(find.text('405 kcal'), findsOneWidget);
    expect(find.text('Chicken'), findsOneWidget);
    expect(find.text('Rice'), findsOneWidget);
    expect(find.text('Add to lunch'), findsOneWidget);

    // Half a serving more of chicken: 200 -> 300 kcal for that part.
    await tester.tap(find.bySemanticsLabel('More, servings of Chicken'));
    await tester.pump();
    expect(find.text('300 kcal'), findsOneWidget);

    // 0 servings removes the part from the total.
    await tester.tap(find.bySemanticsLabel('Less, servings of Rice'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Less, servings of Rice'));
    await tester.pump();
    // Total now only chicken at 1.5 servings: 300 kcal.
    expect(find.text('300 kcal'), findsWidgets);

    // Change the slot, then double-tap add: it must add exactly once.
    await tester.tap(find.text('Dinner'));
    await tester.pump();
    final Finder add = find.text('Add to dinner');
    await tester.tap(add);
    await tester.tap(add);
    await _flush(tester);
    expect(h.assistant.addedMeals, hasLength(1));
    expect(h.assistant.addedMeals.single.$2, MealSlot.dinner);
    expect(h.assistant.addedMeals.single.$1.parts.first.servings, 0);
    expect(h.assistant.addedMeals.single.$1.parts.last.servings, 1.5);
    expect(h.added, 1);
    expect(find.textContaining('added to dinner'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    expect(h.assistant.undoneAdded, hasLength(1));
    expect(find.textContaining('removed from dinner'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing while reading cancels and returns to choice', (
    WidgetTester tester,
  ) async {
    final _Harness h = await _pump(tester);
    h.picker.camera = fakePhoto();
    // Hold the read open until the user closes the reading view.
    h.assistant.holdPhoto = true;
    await tester.tap(find.text('Take a photo'));
    await tester.pump();
    expect(find.text('Finding the food on your plate'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pump();
    await _readDone(tester);
    expect(h.assistant.cancelPhotoCalled, isTrue);
    expect(find.text('Take a photo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a problem shows its message', (WidgetTester tester) async {
    final _Harness h = await _pump(tester);
    await _shoot(
      tester,
      h.picker,
      h.assistant,
      answer: const PhotoProblem('Too dark to read the plate'),
    );
    expect(find.text('Too dark to read the plate'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a photo lost to an Android restart is read on open', (
    WidgetTester tester,
  ) async {
    final _Harness h = await _pump(
      tester,
      prepare: (_Harness h) {
        h.picker.lost = fakePhoto();
        h.assistant.photoAnswer = _food;
      },
    );
    await _readDone(tester);
    await tester.pumpAndSettle();
    expect(h.assistant.readSubjects, <PhotoSubject>[PhotoSubject.food]);
    expect(find.text('Chicken rice bowl'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the camera returns to the choice', (
    WidgetTester tester,
  ) async {
    final _Harness h = await _pump(tester);
    h.picker.camera = null;
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Choose from gallery'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the photo file is deleted unless keepPhotos is on', (
    WidgetTester tester,
  ) async {
    // Real file I/O must run outside the fake clock, so it goes via runAsync.
    final Directory dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('aurora'),
    ))!;
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}${Platform.pathSeparator}meal.png');
    file.writeAsBytesSync(fakePhoto().bytes);

    final _Harness h = await _pump(tester);
    await h.env.settings.setBool(SettingKeys.keepPhotos, false);
    // The settings stream reaches the page through real database I/O.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    h.picker.camera = PickedPhoto(bytes: fakePhoto().bytes, path: file.path);
    h.assistant.photoAnswer = _food;
    await tester.tap(find.text('Take a photo'));
    await tester.pump();
    await _readDone(tester);
    // The settings read and the delete are real I/O: give them real time, and
    // do not pumpAndSettle while the reading view's scan line is animating.
    for (int i = 0; i < 20 && file.existsSync(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(file.existsSync(), isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('photo page fits 360px at 200% text in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      final _Harness h = await _pump(
        tester,
        brightness: brightness,
        scale: 2,
        size: const Size(360, 800),
      );
      h.assistant.photoAnswer = const FoodFound(
        name: 'मुठ्ठो भात र ए',
        parts: <FoodPart>[
          FoodPart(
            name: 'भात quite a long name that keeps going',
            kcal: 205,
            proteinG: 4,
            carbsG: 44,
            fatG: 1,
            amount: 'एक कप إضافة ',
            servings: 1,
          ),
        ],
      );
      await _shoot(tester, h.picker, h.assistant);
      expect(find.byType(PhotoFoodResult), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
