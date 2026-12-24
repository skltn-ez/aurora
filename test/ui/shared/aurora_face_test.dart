import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(
  AuroraFaceKind kind, {
  Brightness brightness = Brightness.light,
  AuroraFaceMood mood = AuroraFaceMood.idle,
  bool reduceMotion = false,
  GlobalKey? boundaryKey,
  bool tickerEnabled = true,
}) {
  final Widget face = AuroraFace(kind: kind, size: 56, mood: mood);
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: brightness == Brightness.dark
        ? AuroraThemeData.dark()
        : AuroraThemeData.light(),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        disableAnimations: reduceMotion,
      ),
      child: Scaffold(
        body: Center(
          child: TickerMode(
            enabled: tickerEnabled,
            child: RepaintBoundary(
              key: boundaryKey,
              child: SizedBox(width: 56, height: 56, child: face),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<Uint8List> _capture(WidgetTester tester, GlobalKey key) async {
  final RenderRepaintBoundary boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  late Uint8List bytes;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: 1);
    final ByteData? data = await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    bytes = data!.buffer.asUint8List();
    image.dispose();
  });
  return bytes;
}

Color _pixel(Uint8List rgba, int width, Offset point) {
  final int x = point.dx.round();
  final int y = point.dy.round();
  final int index = (y * width + x) * 4;
  return Color.fromARGB(
    rgba[index + 3],
    rgba[index],
    rgba[index + 1],
    rgba[index + 2],
  );
}

void main() {
  for (final Brightness brightness in Brightness.values) {
    for (final AuroraFaceKind kind in AuroraFaceKind.values) {
      testWidgets('${kind.name} uses the theme colours in ${brightness.name}', (
        WidgetTester tester,
      ) async {
        final GlobalKey key = GlobalKey();
        await tester.pumpWidget(
          _host(kind, brightness: brightness, boundaryKey: key),
        );
        await tester.pumpAndSettle();

        final AuroraColors colors = AuroraTheme.of(
          tester.element(find.byType(AuroraFace)),
        ).colors;
        final Uint8List pixels = await _capture(tester, key);
        final Color edge = _pixel(pixels, 56, const Offset(6, 28));
        final Color center = _pixel(pixels, 56, const Offset(28, 28));
        expect(edge, kind == AuroraFaceKind.pip ? colors.accent : colors.pill);
        if (kind == AuroraFaceKind.pip) {
          expect(center, colors.accent);
        } else {
          expect(center, colors.pill);
        }
      });
    }
  }

  testWidgets('the face is hidden from screen readers', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AuroraThemeData.light(),
        home: Scaffold(
          body: AuroraPressable(
            semanticLabel: 'Ask Aurora',
            onTap: () {},
            child: const AuroraFace(kind: AuroraFaceKind.smile, size: 56),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Ask Aurora'), findsOneWidget);
    expect(find.bySemanticsLabel('Smile'), findsNothing);
    handle.dispose();
  });

  testWidgets('reduced motion runs no ticker and still shows mood poses', (
    WidgetTester tester,
  ) async {
    final GlobalKey idleKey = GlobalKey();
    await tester.pumpWidget(
      _host(AuroraFaceKind.dot, reduceMotion: true, boundaryKey: idleKey),
    );
    await tester.pump(const Duration(seconds: 12));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.binding.transientCallbackCount, 0);
    final Uint8List idle = await _capture(tester, idleKey);

    final GlobalKey hearingKey = GlobalKey();
    await tester.pumpWidget(
      _host(
        AuroraFaceKind.dot,
        mood: AuroraFaceMood.hearing,
        reduceMotion: true,
        boundaryKey: hearingKey,
      ),
    );
    await tester.pump(const Duration(seconds: 12));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.binding.transientCallbackCount, 0);
    final Uint8List hearing = await _capture(tester, hearingKey);
    expect(hearing, isNot(equals(idle)));

    final GlobalKey thinkingKey = GlobalKey();
    await tester.pumpWidget(
      _host(
        AuroraFaceKind.dot,
        mood: AuroraFaceMood.thinking,
        reduceMotion: true,
        boundaryKey: thinkingKey,
      ),
    );
    await tester.pump(const Duration(seconds: 12));
    expect(tester.binding.hasScheduledFrame, isFalse);
    final Uint8List thinking = await _capture(tester, thinkingKey);
    expect(thinking, isNot(equals(idle)));
  });

  testWidgets('idle blinks on a timer, then stops painting until the next', (
    WidgetTester tester,
  ) async {
    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(_host(AuroraFaceKind.dot, boundaryKey: key));
    await tester.pump();
    final Uint8List open = await _capture(tester, key);

    // The first blink starts at 48% of 5.2 s.
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pump(const Duration(milliseconds: 104));
    final Uint8List closed = await _capture(tester, key);
    expect(closed, isNot(equals(open)));

    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.binding.transientCallbackCount, 0);
    final Uint8List rested = await _capture(tester, key);
    expect(rested, equals(open));

    // No frame is requested while the face waits for the next blink.
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('mood changes animate for 250 ms', (WidgetTester tester) async {
    await tester.pumpWidget(_host(AuroraFaceKind.smile));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(
      _host(AuroraFaceKind.smile, mood: AuroraFaceMood.hearing),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('stopped when off screen and restarted when visible again', (
    WidgetTester tester,
  ) async {
    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(
      _host(AuroraFaceKind.dot, boundaryKey: key, tickerEnabled: false),
    );
    await tester.pump(const Duration(seconds: 12));
    expect(tester.binding.hasScheduledFrame, isFalse);
    final Uint8List offscreen = await _capture(tester, key);

    await tester.pumpWidget(
      _host(AuroraFaceKind.dot, boundaryKey: key, tickerEnabled: true),
    );
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pump(const Duration(milliseconds: 104));
    final Uint8List blinking = await _capture(tester, key);
    expect(blinking, isNot(equals(offscreen)));
    await tester.pumpAndSettle();
  });

  testWidgets('stopped in the background and restarted on resume', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(AuroraFaceKind.dot));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 12));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.binding.transientCallbackCount, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pump(const Duration(milliseconds: 104));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpAndSettle();
  });

  testWidgets('disposing cancels its timers and tickers', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(AuroraFaceKind.smile));
    await tester.pump(const Duration(milliseconds: 2500));
    expect(tester.binding.transientCallbackCount, greaterThan(0));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 15));
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  test('an unknown face id is Smile', () {
    expect(AuroraFaceKind.fromId('ghost'), AuroraFaceKind.smile);
    expect(AuroraFaceKind.fromId(null), AuroraFaceKind.smile);
    expect(AuroraFaceKind.fromId('pip'), AuroraFaceKind.pip);
  });
}
