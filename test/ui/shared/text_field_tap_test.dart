import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a tap on the edge of the box starts typing', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AuroraThemeData.of(Brightness.light),
        home: const Scaffold(
          body: Center(child: AuroraTextField(hintText: 'Name', minHeight: 54)),
        ),
      ),
    );
    final Rect box = tester.getRect(find.byType(AuroraTextField));
    expect(box.height, greaterThanOrEqualTo(44));
    await tester.tapAt(box.topLeft + const Offset(12, 5));
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
  });
}
