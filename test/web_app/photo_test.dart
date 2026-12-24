import 'dart:convert';

import 'package:aurora/ui/photo/photo_page.dart';
import 'package:aurora/ui/photo/photo_ports.dart';
import 'package:aurora/web_app/web_photo_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
  '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  testWidgets('Add a photo asks for a file and reads it in a centred window', (
    WidgetTester tester,
  ) async {
    int asked = 0;
    final BrowserPhotoPicker picker = BrowserPhotoPicker(
      choose: () async {
        asked++;
        return PickedPhoto(bytes: _png);
      },
    );
    await pumpConnected(tester, picker: picker);
    await openTalk(tester);
    await tester.tap(find.bySemanticsLabel('Add a photo').first);
    await flush(tester);
    expect(asked, 1);
    expect(find.byType(PhotoPage), findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Toast'), findsWidgets);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await flush(tester);
    expect(find.byType(PhotoPage), findsNothing);
  });

  testWidgets('Add a receipt asks for a file and shows the receipt window', (
    WidgetTester tester,
  ) async {
    int asked = 0;
    final BrowserPhotoPicker picker = BrowserPhotoPicker(
      choose: () async {
        asked++;
        return PickedPhoto(bytes: _png);
      },
    );
    await pumpConnected(tester, hash: '#/money', picker: picker);
    await tester.tap(find.text('Add a receipt'));
    await flush(tester);
    expect(asked, 1);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Corner Shop'), findsOneWidget);
    expect(find.textContaining('Add'), findsWidgets);
  });

  testWidgets('the computer picker never opens a camera', (
    WidgetTester tester,
  ) async {
    int asked = 0;
    final BrowserPhotoPicker picker = BrowserPhotoPicker(
      choose: () async {
        asked++;
        return null;
      },
    );
    expect(await picker.takePhoto(), isNull);
    expect(await picker.chooseFromGallery(), isNull);
    expect(asked, 2);
  });
}
