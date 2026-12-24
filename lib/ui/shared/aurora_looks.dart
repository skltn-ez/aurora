import 'package:material_ui/material_ui.dart';

import 'aurora_theme.dart';

/// The six colour themes, each in light and dark.
///
/// The values come from the design's `.lt.t-<id>` and `.dk.t-<id>` rules:
/// every theme changes only what differs from Aurora, and the fixed colours
/// (task, food, habit, money, memory, calendar and warnings) never change.
enum AuroraLook {
  aurora('aurora', 'Aurora', 'The look it came with.'),
  sand('sand', 'Sand', 'Warm and soft.'),
  lagoon('lagoon', 'Lagoon', 'Cool blue-green.'),
  plum('plum', 'Plum', 'Violet buttons.'),
  rose('rose', 'Rose', 'Pink and warm.'),
  ink('ink', 'Ink', 'The strongest contrast, on white or true black.');

  const AuroraLook(this.id, this.name, this.description);

  /// The value stored in the `colourLook` setting.
  final String id;

  /// The name shown on screen and in the change history.
  final String name;

  /// The design's one-line description under "Colours".
  final String description;

  /// This theme's palette in [brightness], drawn in the current mode.
  AuroraColors colors(Brightness brightness) =>
      brightness == Brightness.dark ? _dark(this) : _light(this);

  /// The look for a stored id. Anything unknown is Aurora.
  static AuroraLook fromId(String? id) {
    for (final AuroraLook look in values) {
      if (look.id == id) {
        return look;
      }
    }
    return aurora;
  }
}

/// A light theme: the differences from `.lt` plus its calm colours, which in
/// light are the theme's own pill colours.
AuroraColors _light(AuroraLook look) {
  final AuroraColors base = AuroraColors.light;
  final AuroraColors p = switch (look) {
    AuroraLook.aurora => base,
    AuroraLook.sand => base.copyWith(
      ground: const Color(0xFFF4ECE1),
      soft: const Color(0xFFF4ECE1),
      ink: const Color(0xFF1B1206),
      pill: const Color(0xFF43321A),
      pill2: const Color(0xFF614F36),
      onmute: const Color(0xFFD4CCC3),
      bar: const Color(0xFF43321A),
      mute: const Color(0xFF635746),
      mute2: const Color(0xFF6A5D4D),
      mute3: const Color(0xFF7C6F5E),
      mid: const Color(0xFF554838),
      link: const Color(0xFF8A4B01),
      track: const Color(0xFFEDE5DA),
      chip: const Color(0xFFE7DFD4),
      plate: const Color(0xFFD4CCC1),
      undo: const Color(0xFFF9C59C),
      line: const Color(0xFFB6AEA4),
      rest: const Color(0xFFD8D0C5),
      glass: const Color.fromRGBO(224, 214, 201, 0.42),
      accent: const Color(0xFF9E5701),
      wave: const Color(0xFFEE9748),
    ),
    AuroraLook.lagoon => base.copyWith(
      ground: const Color(0xFFE0F1F3),
      soft: const Color(0xFFE0F1F3),
      ink: const Color(0xFF02171A),
      pill: const Color(0xFF033D43),
      pill2: const Color(0xFF285B61),
      onmute: const Color(0xFFC0D2D4),
      bar: const Color(0xFF033D43),
      mute: const Color(0xFF435E61),
      mute2: const Color(0xFF4A6568),
      mute3: const Color(0xFF5C777A),
      mid: const Color(0xFF355053),
      link: const Color(0xFF006B74),
      track: const Color(0xFFD9EAEC),
      chip: const Color(0xFFD3E4E6),
      plate: const Color(0xFFC0D1D3),
      undo: const Color(0xFF90E1EA),
      line: const Color(0xFFA3B3B5),
      rest: const Color(0xFFC4D5D6),
      glass: const Color.fromRGBO(200, 220, 222, 0.42),
      accent: const Color(0xFF037A84),
      wave: const Color(0xFF01C5D4),
    ),
    AuroraLook.plum => base.copyWith(
      ground: const Color(0xFFF0EAF7),
      soft: const Color(0xFFF0EAF7),
      ink: const Color(0xFF17101E),
      pill: const Color(0xFF42255E),
      pill2: const Color(0xFF60437E),
      onmute: const Color(0xFFD3C8E1),
      bar: const Color(0xFF42255E),
      mute: const Color(0xFF5D5468),
      mute2: const Color(0xFF645B6F),
      mute3: const Color(0xFF766D81),
      mid: const Color(0xFF4F4659),
      link: const Color(0xFF6D41A9),
      track: const Color(0xFFE9E3F0),
      chip: const Color(0xFFE2DDEA),
      plate: const Color(0xFFD0CAD7),
      undo: const Color(0xFFD9C6FE),
      line: const Color(0xFFB2ADB9),
      rest: const Color(0xFFD3CEDB),
      glass: const Color.fromRGBO(219, 212, 227, 0.42),
      accent: const Color(0xFF7F47C7),
      wave: const Color(0xFFBC98F9),
    ),
    AuroraLook.rose => base.copyWith(
      ground: const Color(0xFFF8E9EC),
      soft: const Color(0xFFF8E9EC),
      ink: const Color(0xFF1E0E12),
      pill: const Color(0xFF591D2F),
      pill2: const Color(0xFF7B3B4C),
      onmute: const Color(0xFFE1C6CB),
      bar: const Color(0xFF591D2F),
      mute: const Color(0xFF685256),
      mute2: const Color(0xFF6F595D),
      mute3: const Color(0xFF826A6F),
      mid: const Color(0xFF5A4448),
      link: const Color(0xFFA12751),
      track: const Color(0xFFF1E2E4),
      chip: const Color(0xFFEBDBDE),
      plate: const Color(0xFFD8C9CB),
      undo: const Color(0xFFFEBCCA),
      line: const Color(0xFFBAABAE),
      rest: const Color(0xFFDBCCCF),
      glass: const Color.fromRGBO(228, 210, 213, 0.42),
      accent: const Color(0xFFBD245D),
      wave: const Color(0xFFF786A2),
    ),
    AuroraLook.ink => base.copyWith(
      ground: const Color(0xFFFFFFFF),
      card: const Color(0xFFF1F1F1),
      soft: const Color(0xFFFFFFFF),
      pill2: const Color(0xFF262626),
      onmute: const Color(0xFFD6D6D6),
      mute: const Color(0xFF3A3A3A),
      mute2: const Color(0xFF3A3A3A),
      mute3: const Color(0xFF474747),
      mid: const Color(0xFF2E2E2E),
      link: const Color(0xFF0B3FB8),
      track: const Color(0xFFD3D3D3),
      chip: const Color(0xFFE4E4E4),
      plate: const Color(0xFFCFCFCF),
      line: const Color(0xFF8C8C8C),
      rest: const Color(0xFFBDBDBD),
      glass: const Color.fromRGBO(225, 225, 225, 0.55),
      edge: const Color.fromRGBO(0, 0, 0, 0.16),
      accent: const Color(0xFF0B4FD6),
    ),
  };
  // Light has no `.calm` rule: calm uses this theme's own pill colours.
  return p.copyWith(
    calmPill: p.pill,
    calmOnPill: p.onpill,
    calmPill2: p.pill2,
    calmOnMute: p.onmute,
  );
}

/// A dark theme: the differences from `.dk` plus its `.calm` colours.
AuroraColors _dark(AuroraLook look) {
  final AuroraColors base = AuroraColors.dark;
  return switch (look) {
    AuroraLook.aurora => base,
    AuroraLook.sand => base.copyWith(
      blob: const Color(0xFF4F4841),
      ground: const Color(0xFF120D06),
      card: const Color(0xFF231D15),
      soft: const Color(0xFF342E25),
      ink: const Color(0xFFF7F3EF),
      pill: const Color(0xFFE9DCCB),
      onpill: const Color(0xFF1F1404),
      pill2: const Color(0xFFCFC2B1),
      onmute: const Color(0xFF584B38),
      bar: const Color(0xFF342E25),
      mute: const Color(0xFFB2AAA0),
      mute2: const Color(0xFFB2AAA0),
      mute3: const Color(0xFFA29A90),
      mid: const Color(0xFFCEC6BC),
      link: const Color(0xFFEEAE7B),
      track: const Color(0xFF3D372E),
      chip: const Color(0xFF342E25),
      plate: const Color(0xFF484139),
      undo: const Color(0xFF864900),
      line: const Color(0xFF696259),
      rest: const Color(0xFF514B42),
      glass: const Color.fromRGBO(68, 60, 49, 0.55),
      accent: const Color(0xFF9E5701),
      wave: const Color(0xFFEE9748),
      calmPill: const Color(0xFF42382C),
      calmOnPill: const Color(0xFFFFFFFF),
      calmPill2: const Color(0xFF584E41),
      calmOnMute: const Color(0xFFCAC2B8),
    ),
    AuroraLook.lagoon => base.copyWith(
      blob: const Color(0xFF3F4D50),
      ground: const Color(0xFF051012),
      card: const Color(0xFF142122),
      soft: const Color(0xFF243233),
      ink: const Color(0xFFEFF6F6),
      pill: const Color(0xFFC6E5E8),
      onpill: const Color(0xFF001A1D),
      pill2: const Color(0xFFACCBCE),
      onmute: const Color(0xFF355356),
      bar: const Color(0xFF243233),
      mute: const Color(0xFF9FAFB1),
      mute2: const Color(0xFF9FAFB1),
      mute3: const Color(0xFF8F9FA1),
      mid: const Color(0xFFBBCBCD),
      link: const Color(0xFF65D0DC),
      track: const Color(0xFF2D3B3C),
      chip: const Color(0xFF243233),
      plate: const Color(0xFF384547),
      undo: const Color(0xFF016770),
      line: const Color(0xFF586768),
      rest: const Color(0xFF414F50),
      glass: const Color.fromRGBO(48, 65, 66, 0.55),
      accent: const Color(0xFF037A84),
      wave: const Color(0xFF01C5D4),
      calmPill: const Color(0xFF263F41),
      calmOnPill: const Color(0xFFFFFFFF),
      calmPill2: const Color(0xFF3C5558),
      calmOnMute: const Color(0xFFB7C7C9),
    ),
    AuroraLook.plum => base.copyWith(
      blob: const Color(0xFF4D4753),
      ground: const Color(0xFF100C14),
      card: const Color(0xFF201C25),
      soft: const Color(0xFF312D36),
      ink: const Color(0xFFF5F3F8),
      pill: const Color(0xFFE7D5FF),
      onpill: const Color(0xFF1A1223),
      pill2: const Color(0xFFCDBBE4),
      onmute: const Color(0xFF52485D),
      bar: const Color(0xFF312D36),
      mute: const Color(0xFFAEA9B5),
      mute2: const Color(0xFFAEA9B5),
      mute3: const Color(0xFF9E99A5),
      mid: const Color(0xFFCAC5D1),
      link: const Color(0xFFC7AFF5),
      track: const Color(0xFF3A353F),
      chip: const Color(0xFF312D36),
      plate: const Color(0xFF45404A),
      undo: const Color(0xFF6A3EA5),
      line: const Color(0xFF66616C),
      rest: const Color(0xFF4E4954),
      glass: const Color.fromRGBO(64, 58, 70, 0.55),
      accent: const Color(0xFF7F47C7),
      wave: const Color(0xFFBC98F9),
      calmPill: const Color(0xFF403251),
      calmOnPill: const Color(0xFFFFFFFF),
      calmPill2: const Color(0xFF574868),
      calmOnMute: const Color(0xFFC6C1CD),
    ),
    AuroraLook.rose => base.copyWith(
      blob: const Color(0xFF524648),
      ground: const Color(0xFF140B0D),
      card: const Color(0xFF251B1D),
      soft: const Color(0xFF372B2E),
      ink: const Color(0xFFF8F2F3),
      pill: const Color(0xFFFFD0D9),
      onpill: const Color(0xFF230F14),
      pill2: const Color(0xFFE4B6BF),
      onmute: const Color(0xFF5E464A),
      bar: const Color(0xFF372B2E),
      mute: const Color(0xFFB6A7AA),
      mute2: const Color(0xFFB6A7AA),
      mute3: const Color(0xFFA5979A),
      mid: const Color(0xFFD2C3C6),
      link: const Color(0xFFF5A3B5),
      track: const Color(0xFF403436),
      chip: const Color(0xFF372B2E),
      plate: const Color(0xFF4B3F41),
      undo: const Color(0xFF9E244F),
      line: const Color(0xFF6D6062),
      rest: const Color(0xFF54484A),
      glass: const Color.fromRGBO(71, 57, 60, 0.55),
      accent: const Color(0xFFBD245D),
      wave: const Color(0xFFF786A2),
      calmPill: const Color(0xFF502F36),
      calmOnPill: const Color(0xFFFFFFFF),
      calmPill2: const Color(0xFF67444C),
      calmOnMute: const Color(0xFFCEBFC2),
    ),
    AuroraLook.ink => base.copyWith(
      blob: const Color(0xFF4A4A4A),
      ground: const Color(0xFF000000),
      card: const Color(0xFF151515),
      soft: const Color(0xFF2B2B2B),
      ink: const Color(0xFFFFFFFF),
      pill: const Color(0xFFFFFFFF),
      pill2: const Color(0xFFE0E0E0),
      onmute: const Color(0xFF3A3A3A),
      bar: const Color(0xFF2B2B2B),
      mute: const Color(0xFFCFCFCF),
      mute2: const Color(0xFFCFCFCF),
      mute3: const Color(0xFFBDBDBD),
      mid: const Color(0xFFE0E0E0),
      link: const Color(0xFFA9C6FF),
      track: const Color(0xFF3A3A3A),
      chip: const Color(0xFF2B2B2B),
      plate: const Color(0xFF444444),
      line: const Color(0xFF7D7D7D),
      rest: const Color(0xFF5A5A5A),
      glass: const Color.fromRGBO(48, 48, 48, 0.62),
      edge: const Color.fromRGBO(255, 255, 255, 0.26),
      calmPill: const Color(0xFF333333),
      calmOnPill: const Color(0xFFFFFFFF),
      calmPill2: const Color(0xFF4A4A4A),
      calmOnMute: const Color(0xFFD6D6D6),
    ),
  };
}
