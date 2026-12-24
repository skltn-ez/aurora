import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _section(String key, double height) {
  return SizedBox(
    key: ValueKey<String>(key),
    height: height,
    width: double.infinity,
    child: Text(key),
  );
}

Widget _host(Widget child, {double width = 800}) {
  return MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: width, child: child),
      ),
    ),
  );
}

void main() {
  testWidgets('columns fill the first column then the second in order', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        AuroraColumns(
          sections: <AuroraColumnSection>[
            AuroraColumnSection(_section('a', 100)),
            AuroraColumnSection(_section('b', 100)),
            AuroraColumnSection(_section('c', 100)),
            AuroraColumnSection(_section('d', 100)),
          ],
        ),
        width: 800,
      ),
    );

    final Offset a = tester.getTopLeft(find.byKey(const ValueKey('a')));
    final Offset b = tester.getTopLeft(find.byKey(const ValueKey('b')));
    final Offset c = tester.getTopLeft(find.byKey(const ValueKey('c')));
    final Offset d = tester.getTopLeft(find.byKey(const ValueKey('d')));
    expect(a.dx, 0);
    expect(b.dx, 0);
    expect(b.dy, greaterThan(a.dy));
    expect(c.dx, greaterThan(a.dx));
    expect(d.dx, c.dx);
    expect(d.dy, greaterThan(c.dy));
    // Two and two is the closest split.
    expect(a.dy, c.dy);
    expect(b.dy, d.dy);
  });

  testWidgets('columns pick the split with the closest heights', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        AuroraColumns(
          sections: <AuroraColumnSection>[
            AuroraColumnSection(_section('a', 50)),
            AuroraColumnSection(_section('b', 300)),
            AuroraColumnSection(_section('c', 40)),
          ],
        ),
        width: 800,
      ),
    );

    final Offset a = tester.getTopLeft(find.byKey(const ValueKey('a')));
    final Offset b = tester.getTopLeft(find.byKey(const ValueKey('b')));
    final Offset c = tester.getTopLeft(find.byKey(const ValueKey('c')));
    // 50 against 300 + 40 is closer than 50 + 300 against 40, so the first
    // section is alone in the left column and the other two are right.
    expect(a.dx, 0);
    expect(b.dx, greaterThan(a.dx));
    expect(c.dx, b.dx);
    expect(c.dy, greaterThan(b.dy));
  });

  testWidgets('wide sections span both columns and split the flow', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        AuroraColumns(
          sections: <AuroraColumnSection>[
            AuroraColumnSection(_section('a', 80)),
            AuroraColumnSection(_section('wide', 60), wide: true),
            AuroraColumnSection(_section('b', 80)),
            AuroraColumnSection(_section('c', 80)),
          ],
        ),
        width: 800,
      ),
    );

    final Size wide = tester.getSize(find.byKey(const ValueKey('wide')));
    expect(wide.width, 800);
    final Offset a = tester.getTopLeft(find.byKey(const ValueKey('a')));
    final Offset b = tester.getTopLeft(find.byKey(const ValueKey('b')));
    final Offset c = tester.getTopLeft(find.byKey(const ValueKey('c')));
    expect(b.dy, greaterThan(a.dy));
    expect(
      b.dy,
      greaterThan(
        tester.getTopRight(find.byKey(const ValueKey('wide'))).dy - 1,
      ),
    );
    expect(c.dx, greaterThan(b.dx));
    expect(c.dy, b.dy);
  });

  testWidgets('growing a section keeps the columns valid and relayouts', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<double> height = ValueNotifier<double>(40);
    addTearDown(height.dispose);
    await tester.pumpWidget(
      _host(
        ValueListenableBuilder<double>(
          valueListenable: height,
          builder: (BuildContext context, double h, Widget? child) {
            return AuroraColumns(
              sections: <AuroraColumnSection>[
                AuroraColumnSection(_section('a', h)),
                AuroraColumnSection(_section('b', 100)),
                AuroraColumnSection(_section('c', 100)),
                AuroraColumnSection(_section('d', 100)),
              ],
            );
          },
        ),
        width: 800,
      ),
    );
    final Size sizeBefore = tester.getSize(find.byType(AuroraColumns));
    height.value = 500;
    await tester.pump();
    final Size sizeAfter = tester.getSize(find.byType(AuroraColumns));
    expect(sizeAfter.height, greaterThan(sizeBefore.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('one column below 600 wide', (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(
        AuroraColumns(
          sections: <AuroraColumnSection>[
            AuroraColumnSection(_section('a', 80)),
            AuroraColumnSection(_section('b', 80)),
            AuroraColumnSection(_section('c', 80)),
          ],
        ),
        width: 560,
      ),
    );
    final Offset a = tester.getTopLeft(find.byKey(const ValueKey('a')));
    final Offset b = tester.getTopLeft(find.byKey(const ValueKey('b')));
    final Offset c = tester.getTopLeft(find.byKey(const ValueKey('c')));
    expect(b.dx, a.dx);
    expect(c.dx, a.dx);
    expect(b.dy, greaterThan(a.dy));
    expect(c.dy, greaterThan(b.dy));
  });

  testWidgets('columns work inside a scroll view and keep tab order', (
    WidgetTester tester,
  ) async {
    final List<FocusNode> nodes = <FocusNode>[
      for (int i = 0; i < 3; i++) FocusNode(),
    ];
    addTearDown(() {
      for (final FocusNode node in nodes) {
        node.dispose();
      }
    });
    await tester.pumpWidget(
      _host(
        SingleChildScrollView(
          child: AuroraColumns(
            sections: <AuroraColumnSection>[
              for (int i = 0; i < 3; i++)
                AuroraColumnSection(
                  SizedBox(
                    height: 200,
                    child: TextField(focusNode: nodes[i], key: ValueKey(i)),
                  ),
                ),
            ],
          ),
        ),
        width: 800,
      ),
    );
    expect(tester.takeException(), isNull);
    nodes[0].requestFocus();
    await tester.pump();
    final TextField field = tester.widget<TextField>(
      find.byKey(const ValueKey(0)),
    );
    expect(field.focusNode, nodes[0]);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(nodes[1].hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(nodes[2].hasFocus, isTrue);
    // The widget tree keeps A, B, C order, so tabs and screen readers read
    // the sections in their logical order even when C is in the second column.
    final List<TextField> fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields.map((TextField f) => f.key).toList(), <Key>[
      const ValueKey<int>(0),
      const ValueKey<int>(1),
      const ValueKey<int>(2),
    ]);
  });
}
