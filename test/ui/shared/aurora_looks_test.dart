import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// WCAG contrast ratio between two colours (1 to 21).
double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double hi = la > lb ? la : lb;
  final double lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// The colours that never change with the look: the design's fixed task,
/// food, habit, money, memory, calendar and warning colours.
final Map<String, Color Function(AuroraColors)> _fixed =
    <String, Color Function(AuroraColors)>{
      'actionBlue': (AuroraColors c) => c.actionBlue,
      'orange': (AuroraColors c) => c.orange,
      'lime': (AuroraColors c) => c.lime,
      'green': (AuroraColors c) => c.green,
      'red': (AuroraColors c) => c.red,
      'redsoft': (AuroraColors c) => c.redsoft,
      'redink': (AuroraColors c) => c.redink,
      'blue': (AuroraColors c) => c.blue,
      'peach': (AuroraColors c) => c.peach,
      'money': (AuroraColors c) => c.money,
      'moneyInk': (AuroraColors c) => c.moneyInk,
      'alertBlue': (AuroraColors c) => c.alertBlue,
      'alertBlueDeep': (AuroraColors c) => c.alertBlueDeep,
      'white': (AuroraColors c) => c.white,
      'black': (AuroraColors c) => c.black,
    };

void main() {
  group('contrast in every look and brightness', () {
    for (final Brightness brightness in Brightness.values) {
      for (final AuroraLook look in AuroraLook.values) {
        test('${look.name} ${brightness.name} keeps text readable', () {
          final AuroraColors c = look.colors(brightness);
          const Color white = Color(0xFFFFFFFF);
          expect(
            _contrast(c.ink, c.card),
            greaterThanOrEqualTo(4.5),
            reason: 'ink on card',
          );
          expect(
            _contrast(c.onpill, c.pill),
            greaterThanOrEqualTo(4.5),
            reason: 'onpill on pill',
          );
          expect(
            _contrast(c.mute, c.ground),
            greaterThanOrEqualTo(4.5),
            reason: 'mute on ground',
          );
          expect(
            _contrast(c.mute, c.card),
            greaterThanOrEqualTo(4.5),
            reason: 'mute on card',
          );
          expect(
            _contrast(white, c.accent),
            greaterThanOrEqualTo(4.5),
            reason: 'white on accent',
          );
          expect(
            _contrast(c.moneyInk, c.money),
            greaterThanOrEqualTo(4.5),
            reason: 'moneyInk on money',
          );
        });
      }
    }
  });

  test('money is clearly different from the habit green in every look', () {
    for (final Brightness brightness in Brightness.values) {
      for (final AuroraLook look in AuroraLook.values) {
        final AuroraColors c = look.colors(brightness);
        expect(c.money, isNot(c.pale), reason: '${look.name} money bg');
        expect(c.money, isNot(c.green), reason: '${look.name} money bg');
        expect(c.moneyInk, isNot(c.gtext), reason: '${look.name} money ink');
        expect(c.moneyInk, isNot(c.green), reason: '${look.name} money ink');
        final double moneyHue = HSVColor.fromColor(c.money).hue;
        final double habitHue = HSVColor.fromColor(c.pale).hue;
        final double apart = (moneyHue - habitHue).abs();
        expect(
          apart > 180 ? 360 - apart : apart,
          greaterThan(30),
          reason: '${look.name} ${brightness.name} hue',
        );
      }
    }
  });

  test(
    'money is pale with dark ink in light and deep with light ink in dark',
    () {
      final AuroraColors light = AuroraColors.light;
      final AuroraColors dark = AuroraColors.dark;
      expect(light.money.computeLuminance(), greaterThan(0.5));
      expect(light.moneyInk.computeLuminance(), lessThan(0.2));
      expect(dark.money.computeLuminance(), lessThan(0.2));
      expect(dark.moneyInk.computeLuminance(), greaterThan(0.5));
    },
  );

  test('fixed colours are the same in every look of one brightness', () {
    for (final Brightness brightness in Brightness.values) {
      final AuroraColors base = AuroraLook.aurora.colors(brightness);
      for (final AuroraLook look in AuroraLook.values) {
        final AuroraColors c = look.colors(brightness);
        for (final MapEntry<String, Color Function(AuroraColors)> e
            in _fixed.entries) {
          expect(
            e.value(c),
            e.value(base),
            reason: '${e.key} in ${look.name} ${brightness.name}',
          );
        }
      }
    }
  });

  test('a few values per look match the design CSS', () {
    expect(
      AuroraLook.sand.colors(Brightness.light).accent,
      const Color(0xFF9E5701),
    );
    expect(
      AuroraLook.sand.colors(Brightness.light).wave,
      const Color(0xFFEE9748),
    );
    expect(
      AuroraLook.sand.colors(Brightness.light).ground,
      const Color(0xFFF4ECE1),
    );
    expect(
      AuroraLook.lagoon.colors(Brightness.dark).link,
      const Color(0xFF65D0DC),
    );
    expect(
      AuroraLook.plum.colors(Brightness.light).accent,
      const Color(0xFF7F47C7),
    );
    expect(
      AuroraLook.plum.colors(Brightness.dark).ground,
      const Color(0xFF100C14),
    );
    expect(
      AuroraLook.plum.colors(Brightness.dark).pill,
      const Color(0xFFE7D5FF),
    );
    expect(
      AuroraLook.rose.colors(Brightness.light).ground,
      const Color(0xFFF8E9EC),
    );
    expect(
      AuroraLook.rose.colors(Brightness.light).accent,
      const Color(0xFFBD245D),
    );
    expect(
      AuroraLook.ink.colors(Brightness.dark).ground,
      const Color(0xFF000000),
    );
    expect(AuroraLook.ink.colors(Brightness.dark).ink, const Color(0xFFFFFFFF));
    expect(
      AuroraLook.ink.colors(Brightness.light).accent,
      const Color(0xFF0B4FD6),
    );
    expect(
      AuroraLook.aurora.colors(Brightness.dark).accent,
      const Color(0xFF1F6BFF),
    );
  });

  test('fromId gives Aurora for no id or an unknown id', () {
    expect(AuroraLook.fromId(null), AuroraLook.aurora);
    expect(AuroraLook.fromId(''), AuroraLook.aurora);
    expect(AuroraLook.fromId('neon'), AuroraLook.aurora);
    expect(AuroraLook.fromId('PLUM'), AuroraLook.aurora);
  });

  test('fromId finds every look by its stored id', () {
    for (final AuroraLook look in AuroraLook.values) {
      expect(AuroraLook.fromId(look.id), look);
    }
    expect(AuroraLook.fromId('plum').name, 'Plum');
    expect(
      AuroraLook.values.map((AuroraLook l) => l.id).toSet().length,
      AuroraLook.values.length,
    );
  });
}
