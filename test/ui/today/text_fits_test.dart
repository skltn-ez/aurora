import 'dart:io';

import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/agenda_page.dart';
import 'package:aurora/ui/today/greetings.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:aurora/ui/today/today_widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import '../habits/habit_test_support.dart' show habitApp;

/// The real font: the test font is far wider.
Future<void> _loadFonts() async {
  for (final (String name, String file) in const <(String, String)>[
    ('Albert Sans', 'AlbertSans.ttf'),
    ('Yellowtail', 'Yellowtail-Regular.ttf'),
  ]) {
    final ByteData bytes = ByteData.sublistView(
      File('assets/fonts/$file').readAsBytesSync(),
    );
    await (FontLoader(name)..addFont(Future<ByteData>.value(bytes))).load();
  }
}

/// True when the text is cut with "...".
bool _cut(WidgetTester tester, Finder text) => tester
    .renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .didExceedMaxLines;

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const String _group = 'Household and family';

Future<Env> _seeded() async {
  final Env env = Env();
  final TaskGroup group = await env.groups.createGroup(
    name: _group,
    color: kGroupColors.first.$2,
  );
  await env.tasks.createTask(
    title: 'Water plants',
    day: '2025-12-22',
    timeMinutes: 22 * 60 + 45,
    groupId: group.id,
  );
  return env;
}

/// The group's dot is beside the first line of its name, not above it.
void _expectDotBeside(WidgetTester tester) {
  final Rect name = tester.getRect(find.text(_group).last);
  final Finder dot = find.byWidgetPredicate(
    (Widget w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration! as BoxDecoration).shape == BoxShape.circle &&
        w.constraints?.maxWidth == 10,
  );
  final Rect mark = tester.getRect(dot.last);
  expect(mark.right, lessThan(name.left));
  expect(mark.center.dy, greaterThan(name.top));
  expect(mark.center.dy, lessThan(name.bottom));
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('every greeting fits whole in the header at 2.0x', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final Env env = await _seeded();
    addTearDown(env.close);
    await tester.pumpWidget(
      habitApp(
        env,
        TodayPage(
          onOpenAgenda: () {},
          onOpenHabits: () {},
          onOpenSettings: () {},
          onOpenCalendars: () {},
          onOpenFood: () {},
          onOpenMoney: () {},
          onOpenTalk: () {},
          onOpenCamera: () {},
        ),
        textScale: 2,
      ),
    );
    await tester.pumpAndSettle();
    final RenderBox box = tester.renderObject(find.byType(GreetingTitle));
    final double width = box.constraints.maxWidth;
    final List<String> cut = <String>[];
    for (final List<String> pool in <List<String>>[
      greetMorning,
      greetAfternoon,
      greetEvening,
      greetNight,
      greetDone,
      greetEmpty,
      greetMonday,
      greetFriday,
      greetWeekend,
    ]) {
      for (final String line in pool) {
        await tester.pumpWidget(
          habitApp(
            env,
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: GreetingTitle(text: greetWith(line, '')),
              ),
            ),
            textScale: 2,
          ),
        );
        if (_cut(tester, find.byType(GreetingTitle))) cut.add(line);
      }
    }
    expect(cut, isEmpty, reason: 'at $width wide');
  });

  for (final double scale in const <double>[1.0, 1.3, 2.0]) {
    testWidgets('Today shows its header and cards whole, ${scale}x', (
      WidgetTester tester,
    ) async {
      _phone(tester);
      final Env env = await _seeded();
      addTearDown(env.close);
      await tester.pumpWidget(
        habitApp(
          env,
          TodayPage(
            onOpenAgenda: () {},
            onOpenHabits: () {},
            onOpenSettings: () {},
            onOpenCalendars: () {},
            onOpenFood: () {},
            onOpenMoney: () {},
            onOpenTalk: () {},
            onOpenCamera: () {},
          ),
          textScale: scale,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        _cut(tester, find.byType(GreetingTitle).first),
        isFalse,
        reason: 'greeting',
      );
      for (final String part in <String>[' to do', 'kcal left']) {
        final Finder text = find.textContaining(part).first;
        expect(_cut(tester, text), isFalse, reason: part);
      }
      final Finder bars = find.descendant(
        of: find.byType(DaySummaryCards),
        matching: find.byType(AuroraProgressBar),
      );
      expect(tester.getTopLeft(bars.first).dy, tester.getTopLeft(bars.last).dy);
      _expectDotBeside(tester);
    });

    testWidgets('What is next keeps a time on one line, ${scale}x', (
      WidgetTester tester,
    ) async {
      _phone(tester);
      final Env env = await _seeded();
      addTearDown(env.close);
      await tester.pumpWidget(
        habitApp(
          env,
          AgendaPage(onBack: () {}, onOpenCalendars: () {}, onSyncNow: () {}),
          textScale: scale,
        ),
      );
      await tester.pumpAndSettle();

      final Finder time = find.text('10:45 pm');
      final RenderParagraph text = tester.renderObject<RenderParagraph>(
        find.descendant(of: time, matching: find.byType(RichText)),
      );
      // One line high, and no wider than its column.
      expect(text.size.height, lessThan(text.getMaxIntrinsicWidth(1000) / 2));
      expect(
        text.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(text.size.width + 0.5),
      );
      _expectDotBeside(tester);
    });
  }
}
