import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  testWidgets('dock shadow paints only outside the rounded glass pill', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 180);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AuroraThemeData.light(),
          home: Scaffold(
            backgroundColor: const Color(0xFFFFFFFF),
            body: Center(
              child: AuroraDock(
                selectedIndex: 0,
                onTabSelected: (_) {},
                onTalk: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder glass = find.byType(BackdropFilter);
    expect(glass, findsOneWidget);
    final Rect pill = tester.getRect(glass);

    // The dock keeps its 48 px tap targets and 56 px mic target.
    final SemanticsHandle handle = tester.ensureSemantics();
    expect(tester.getSize(find.bySemanticsLabel('Food')).height, 48);
    expect(tester.getSize(find.bySemanticsLabel('Talk to Aurora')).height, 56);
    handle.dispose();

    final Uint8List pixels = await _capture(tester, key);
    const int width = 390;

    // Inside the bottom of the glass, away from the selected blob and label.
    // With the shadow clipped out this is the glass over white: around
    // (238, 239, 242). A shadow painted underneath would darken it noticeably.
    final Color inside = _pixel(
      pixels,
      width,
      Offset(pill.left + pill.width * 0.65, pill.bottom - 6),
    );
    expect(inside.r, greaterThan(0.90));
    expect(inside.g, greaterThan(0.90));
    expect(inside.b, greaterThan(0.92));

    // Below the pill the shadow is still visible and softer further away.
    final Color nearShadow = _pixel(
      pixels,
      width,
      Offset(pill.center.dx, pill.bottom + 6),
    );
    final Color farShadow = _pixel(
      pixels,
      width,
      Offset(pill.center.dx, pill.bottom + 28),
    );
    expect(nearShadow.b, lessThan(0.98));
    expect(farShadow.b, greaterThan(nearShadow.b));
    expect(farShadow.b, lessThanOrEqualTo(1.0));
  });
}
