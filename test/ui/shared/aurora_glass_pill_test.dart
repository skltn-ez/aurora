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

Widget _host(Widget child, {Brightness brightness = Brightness.light}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AuroraThemeData.of(brightness),
    home: Scaffold(backgroundColor: const Color(0xFFFFFFFF), body: child),
  );
}

void main() {
  testWidgets('applies its radius and padding around the child', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        Center(
          child: AuroraGlassPill(
            radius: 20,
            padding: const EdgeInsets.all(10),
            child: const SizedBox(width: 20, height: 20),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(AuroraGlassPill)), const Size(40, 40));
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AuroraGlassPill),
        matching: find.byType(RepaintBoundary),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the shadow paints only outside the glass', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 180);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: _host(
          Center(
            child: AuroraGlassPill(
              radius: 30,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: const SizedBox(width: 120, height: 44),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Rect pill = tester.getRect(find.byType(BackdropFilter));
    final Uint8List pixels = await _capture(tester, key);

    // Inside the pill, away from any text, the white card tint over white
    // stays bright. A shadow painted underneath would darken this.
    final Color inside = _pixel(
      pixels,
      390,
      Offset(pill.left + pill.width * 0.2, pill.center.dy),
    );
    expect(inside.r, greaterThan(0.97));
    expect(inside.g, greaterThan(0.97));
    expect(inside.b, greaterThan(0.97));

    final Color nearShadow = _pixel(
      pixels,
      390,
      Offset(pill.center.dx, pill.bottom + 6),
    );
    final Color farShadow = _pixel(
      pixels,
      390,
      Offset(pill.center.dx, pill.bottom + 34),
    );
    expect(nearShadow.b, lessThan(0.99));
    expect(farShadow.b, greaterThan(nearShadow.b));
  });

  testWidgets('high contrast uses the solid card colour and skips the blur', (
    WidgetTester tester,
  ) async {
    for (final Brightness brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AuroraThemeData.of(brightness),
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(highContrast: true),
            child: child!,
          ),
          home: const Scaffold(
            body: Center(
              child: AuroraGlassPill(
                radius: 20,
                padding: EdgeInsets.all(10),
                child: SizedBox(width: 20, height: 20),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsNothing);
      final DecoratedBox box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(AuroraGlassPill),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final AuroraColors c = AuroraTheme.of(
        tester.element(find.byType(AuroraGlassPill)),
      ).colors;
      expect((box.decoration as BoxDecoration).color, c.card);
    }
  });

  testWidgets('pills in a BackdropGroup share the group filter', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        BackdropGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const <Widget>[
              AuroraGlassPill(
                radius: 20,
                padding: EdgeInsets.all(8),
                child: SizedBox(width: 20, height: 20),
              ),
              AuroraGlassPill(
                radius: 20,
                padding: EdgeInsets.all(8),
                child: SizedBox(width: 20, height: 20),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(BackdropFilter), findsNWidgets(2));
    for (final BackdropFilter filter in tester.widgetList<BackdropFilter>(
      find.byType(BackdropFilter),
    )) {
      expect(filter.enabled, isTrue);
    }
    expect(tester.takeException(), isNull);
  });
}
