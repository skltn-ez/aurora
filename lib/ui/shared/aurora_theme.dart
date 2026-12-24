import 'package:material_ui/material_ui.dart';

import 'aurora_looks.dart';
import 'fonts.dart';

/// Every colour variable in the Aurora design, with its exact light and dark
/// value, plus the fixed accent colours used across the app.
@immutable
class AuroraColors {
  const AuroraColors({
    required this.ground,
    required this.card,
    required this.soft,
    required this.ink,
    required this.pill,
    required this.onpill,
    required this.pill2,
    required this.onmute,
    required this.bar,
    required this.mute,
    required this.mute2,
    required this.mute3,
    required this.mid,
    required this.link,
    required this.track,
    required this.blue,
    required this.peach,
    required this.money,
    required this.moneyInk,
    required this.redsoft,
    required this.redink,
    required this.red,
    required this.chip,
    required this.plate,
    required this.undo,
    required this.line,
    required this.blob,
    required this.pale,
    required this.gtext,
    required this.rest,
    required this.glass,
    required this.edge,
    required this.accent,
    required this.wave,
    required this.calmPill,
    required this.calmOnPill,
    required this.calmPill2,
    required this.calmOnMute,
    required this.actionBlue,
    required this.orange,
    required this.lime,
    required this.saved,
    required this.green,
    required this.switchOff,
    required this.boxEdge,
    required this.alertBlue,
    required this.alertBlueDeep,
    required this.white,
    required this.black,
  });

  final Color ground;
  final Color card;
  final Color soft;
  final Color ink;
  final Color pill;
  final Color onpill;
  final Color pill2;
  final Color onmute;
  final Color bar;
  final Color mute;
  final Color mute2;
  final Color mute3;
  final Color mid;
  final Color link;
  final Color track;
  final Color blue;
  final Color peach;

  /// The soft highlight behind amounts of money, and the ink on it.
  final Color money;
  final Color moneyInk;
  final Color redsoft;
  final Color redink;
  final Color red;
  final Color chip;
  final Color plate;
  final Color undo;
  final Color line;
  final Color blob;
  final Color pale;
  final Color gtext;
  final Color rest;
  final Color glass;
  final Color edge;

  /// The theme's own action colour, for switches, the Send button, progress,
  /// focus and selection. It changes with the colour theme.
  final Color accent;

  /// The listening bars in Talk. It changes with the colour theme.
  final Color wave;

  /// Suggestion cards use a quieter pill in dark mode.
  final Color calmPill;
  final Color calmOnPill;
  final Color calmPill2;
  final Color calmOnMute;

  // Fixed accents from the design (same in light and dark).
  final Color actionBlue;
  final Color orange;
  final Color lime;

  /// The darker lime for money set aside for wishes, readable in both modes.
  final Color saved;
  final Color green;
  final Color switchOff;
  final Color boxEdge;
  final Color alertBlue;
  final Color alertBlueDeep;
  final Color white;
  final Color black;

  /// Light palette (`.lt` in the design).
  static const AuroraColors light = AuroraColors(
    ground: Color(0xFFECEDF0),
    card: Color(0xFFFFFFFF),
    soft: Color(0xFFECEDF0),
    ink: Color(0xFF000000),
    pill: Color(0xFF000000),
    onpill: Color(0xFFFFFFFF),
    pill2: Color(0xFF2C2D30),
    onmute: Color(0xFFC4C8CF),
    bar: Color(0xFF000000),
    mute: Color(0xFF535963),
    mute2: Color(0xFF5A6069),
    mute3: Color(0xFF6B727C),
    mid: Color(0xFF454B54),
    link: Color(0xFF1F5FE0),
    track: Color(0xFFE4E6EA),
    blue: Color(0xFFCFE0FF),
    peach: Color(0xFFFFD9AE),
    money: Color(0xFFE4F6B5),
    moneyInk: Color(0xFF243300),
    redsoft: Color(0xFFFBE3DD),
    redink: Color(0xFF8A2410),
    red: Color(0xFFA32A12),
    chip: Color(0xFFDDE0E5),
    plate: Color(0xFFC3CFD7),
    undo: Color(0xFFA9C6FF),
    line: Color(0xFFA9B0BA),
    blob: Color(0xFFFFFFFF),
    pale: Color(0xFFBFE6D2),
    gtext: Color(0xFF14774F),
    rest: Color(0xFFCDD1D8),
    glass: Color.fromRGBO(214, 218, 225, 0.42),
    edge: Color.fromRGBO(255, 255, 255, 0.55),
    accent: Color(0xFF1F6BFF),
    wave: Color(0xFF6FA0FF),
    calmPill: Color(0xFF000000),
    calmOnPill: Color(0xFFFFFFFF),
    calmPill2: Color(0xFF2C2D30),
    calmOnMute: Color(0xFFC4C8CF),
    actionBlue: Color(0xFF1F6BFF),
    orange: Color(0xFFF08A24),
    lime: Color(0xFF93D90A),
    saved: Color(0xFF5B8A00),
    green: Color(0xFF14774F),
    switchOff: Color(0xFF8A919B),
    boxEdge: Color(0xFF8A919B),
    alertBlue: Color(0xFF1F5FE0),
    alertBlueDeep: Color(0xFF143F96),
    white: Color(0xFFFFFFFF),
    black: Color(0xFF000000),
  );

  /// Dark palette (`.dk` in the design).
  static const AuroraColors dark = AuroraColors(
    ground: Color(0xFF0D0E10),
    card: Color(0xFF1B1D20),
    soft: Color(0xFF2C2F34),
    ink: Color(0xFFF3F4F6),
    pill: Color(0xFFF3F4F6),
    onpill: Color(0xFF000000),
    pill2: Color(0xFFD5D8DE),
    onmute: Color(0xFF535963),
    bar: Color(0xFF2C2F34),
    mute: Color(0xFFA6ACB6),
    mute2: Color(0xFFA6ACB6),
    mute3: Color(0xFF959CA6),
    mid: Color(0xFFC3C8D0),
    link: Color(0xFF86AEFF),
    track: Color(0xFF34383E),
    blue: Color(0xFF22355C),
    peach: Color(0xFF5C3B14),
    money: Color(0xFF2E3D12),
    moneyInk: Color(0xFFD6F0A4),
    redsoft: Color(0xFF4A231B),
    redink: Color(0xFFFFB4A3),
    red: Color(0xFFFF8E75),
    chip: Color(0xFF2C2F34),
    plate: Color(0xFF3A444C),
    undo: Color(0xFF1F5FE0),
    line: Color(0xFF5D646E),
    blob: Color(0xFF454A52),
    pale: Color(0xFF1D4C38),
    gtext: Color(0xFF5FD69D),
    rest: Color(0xFF474C54),
    glass: Color.fromRGBO(58, 62, 69, 0.55),
    edge: Color.fromRGBO(255, 255, 255, 0.12),
    accent: Color(0xFF1F6BFF),
    wave: Color(0xFF6FA0FF),
    calmPill: Color(0xFF363A41),
    calmOnPill: Color(0xFFFFFFFF),
    calmPill2: Color(0xFF4B5059),
    calmOnMute: Color(0xFFBFC4CD),
    actionBlue: Color(0xFF1F6BFF),
    orange: Color(0xFFF08A24),
    lime: Color(0xFF93D90A),
    saved: Color(0xFFA6D64A),
    green: Color(0xFF14774F),
    switchOff: Color(0xFF8A919B),
    boxEdge: Color(0xFF8A919B),
    alertBlue: Color(0xFF1F5FE0),
    alertBlueDeep: Color(0xFF143F96),
    white: Color(0xFFFFFFFF),
    black: Color(0xFF000000),
  );

  static AuroraColors lerp(AuroraColors a, AuroraColors b, double t) {
    Color c(Color x, Color y) => Color.lerp(x, y, t)!;
    return AuroraColors(
      ground: c(a.ground, b.ground),
      card: c(a.card, b.card),
      soft: c(a.soft, b.soft),
      ink: c(a.ink, b.ink),
      pill: c(a.pill, b.pill),
      onpill: c(a.onpill, b.onpill),
      pill2: c(a.pill2, b.pill2),
      onmute: c(a.onmute, b.onmute),
      bar: c(a.bar, b.bar),
      mute: c(a.mute, b.mute),
      mute2: c(a.mute2, b.mute2),
      mute3: c(a.mute3, b.mute3),
      mid: c(a.mid, b.mid),
      link: c(a.link, b.link),
      track: c(a.track, b.track),
      blue: c(a.blue, b.blue),
      peach: c(a.peach, b.peach),
      money: c(a.money, b.money),
      moneyInk: c(a.moneyInk, b.moneyInk),
      redsoft: c(a.redsoft, b.redsoft),
      redink: c(a.redink, b.redink),
      red: c(a.red, b.red),
      chip: c(a.chip, b.chip),
      plate: c(a.plate, b.plate),
      undo: c(a.undo, b.undo),
      line: c(a.line, b.line),
      blob: c(a.blob, b.blob),
      pale: c(a.pale, b.pale),
      gtext: c(a.gtext, b.gtext),
      rest: c(a.rest, b.rest),
      glass: c(a.glass, b.glass),
      edge: c(a.edge, b.edge),
      accent: c(a.accent, b.accent),
      wave: c(a.wave, b.wave),
      calmPill: c(a.calmPill, b.calmPill),
      calmOnPill: c(a.calmOnPill, b.calmOnPill),
      calmPill2: c(a.calmPill2, b.calmPill2),
      calmOnMute: c(a.calmOnMute, b.calmOnMute),
      actionBlue: c(a.actionBlue, b.actionBlue),
      orange: c(a.orange, b.orange),
      lime: c(a.lime, b.lime),
      saved: c(a.saved, b.saved),
      green: c(a.green, b.green),
      switchOff: c(a.switchOff, b.switchOff),
      boxEdge: c(a.boxEdge, b.boxEdge),
      alertBlue: c(a.alertBlue, b.alertBlue),
      alertBlueDeep: c(a.alertBlueDeep, b.alertBlueDeep),
      white: c(a.white, b.white),
      black: c(a.black, b.black),
    );
  }

  /// A palette with some values replaced. Colour themes keep their definition
  /// short by changing only what differs from Aurora.
  AuroraColors copyWith({
    Color? ground,
    Color? card,
    Color? soft,
    Color? ink,
    Color? pill,
    Color? onpill,
    Color? pill2,
    Color? onmute,
    Color? bar,
    Color? mute,
    Color? mute2,
    Color? mute3,
    Color? mid,
    Color? link,
    Color? track,
    Color? blue,
    Color? peach,
    Color? money,
    Color? moneyInk,
    Color? redsoft,
    Color? redink,
    Color? red,
    Color? chip,
    Color? plate,
    Color? undo,
    Color? line,
    Color? blob,
    Color? pale,
    Color? gtext,
    Color? rest,
    Color? glass,
    Color? edge,
    Color? accent,
    Color? wave,
    Color? calmPill,
    Color? calmOnPill,
    Color? calmPill2,
    Color? calmOnMute,
    Color? actionBlue,
    Color? orange,
    Color? lime,
    Color? saved,
    Color? green,
    Color? switchOff,
    Color? boxEdge,
    Color? alertBlue,
    Color? alertBlueDeep,
    Color? white,
    Color? black,
  }) {
    return AuroraColors(
      ground: ground ?? this.ground,
      card: card ?? this.card,
      soft: soft ?? this.soft,
      ink: ink ?? this.ink,
      pill: pill ?? this.pill,
      onpill: onpill ?? this.onpill,
      pill2: pill2 ?? this.pill2,
      onmute: onmute ?? this.onmute,
      bar: bar ?? this.bar,
      mute: mute ?? this.mute,
      mute2: mute2 ?? this.mute2,
      mute3: mute3 ?? this.mute3,
      mid: mid ?? this.mid,
      link: link ?? this.link,
      track: track ?? this.track,
      blue: blue ?? this.blue,
      peach: peach ?? this.peach,
      money: money ?? this.money,
      moneyInk: moneyInk ?? this.moneyInk,
      redsoft: redsoft ?? this.redsoft,
      redink: redink ?? this.redink,
      red: red ?? this.red,
      chip: chip ?? this.chip,
      plate: plate ?? this.plate,
      undo: undo ?? this.undo,
      line: line ?? this.line,
      blob: blob ?? this.blob,
      pale: pale ?? this.pale,
      gtext: gtext ?? this.gtext,
      rest: rest ?? this.rest,
      glass: glass ?? this.glass,
      edge: edge ?? this.edge,
      accent: accent ?? this.accent,
      wave: wave ?? this.wave,
      calmPill: calmPill ?? this.calmPill,
      calmOnPill: calmOnPill ?? this.calmOnPill,
      calmPill2: calmPill2 ?? this.calmPill2,
      calmOnMute: calmOnMute ?? this.calmOnMute,
      actionBlue: actionBlue ?? this.actionBlue,
      orange: orange ?? this.orange,
      lime: lime ?? this.lime,
      saved: saved ?? this.saved,
      green: green ?? this.green,
      switchOff: switchOff ?? this.switchOff,
      boxEdge: boxEdge ?? this.boxEdge,
      alertBlue: alertBlue ?? this.alertBlue,
      alertBlueDeep: alertBlueDeep ?? this.alertBlueDeep,
      white: white ?? this.white,
      black: black ?? this.black,
    );
  }
}

/// Corner radii used by the design.
@immutable
class AuroraRadii {
  const AuroraRadii({
    this.r3 = 3,
    this.r4 = 4,
    this.r6 = 6,
    this.r7 = 7,
    this.r8 = 8,
    this.r10 = 10,
    this.r12 = 12,
    this.r16 = 16,
    this.r20 = 20,
    this.r22 = 22,
    this.r24 = 24,
    this.r28 = 28,
    this.r32 = 32,
    this.r999 = 999,
  });

  final double r3;
  final double r4;
  final double r6;
  final double r7;
  final double r8;
  final double r10;
  final double r12;
  final double r16;
  final double r20;
  final double r22;
  final double r24;
  final double r28;
  final double r32;
  final double r999;

  double get dot => r4;
  double get meal => r12;
  double get field => r16;
  double get control => r20;
  double get inner => r22;
  double get cardSmall => r24;
  double get card => r28;
  double get sheet => r32;
  double get pill => r999;

  static AuroraRadii lerp(AuroraRadii a, AuroraRadii b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    return AuroraRadii(
      r3: l(a.r3, b.r3),
      r4: l(a.r4, b.r4),
      r6: l(a.r6, b.r6),
      r7: l(a.r7, b.r7),
      r8: l(a.r8, b.r8),
      r10: l(a.r10, b.r10),
      r12: l(a.r12, b.r12),
      r16: l(a.r16, b.r16),
      r20: l(a.r20, b.r20),
      r22: l(a.r22, b.r22),
      r24: l(a.r24, b.r24),
      r28: l(a.r28, b.r28),
      r32: l(a.r32, b.r32),
      r999: l(a.r999, b.r999),
    );
  }
}

/// Text styles with the design's sizes, weights and line heights.
///
/// Colours are left unset so each widget can apply the right token.
@immutable
class AuroraTextStyles {
  const AuroraTextStyles({
    required this.script50,
    required this.script44,
    required this.script38,
    required this.script34,
    required this.title24,
    required this.title21,
    required this.title18,
    required this.stat26,
    required this.amount34,
    required this.body16,
    required this.body15,
    required this.body15Medium,
    required this.body15Semi,
    required this.body14,
    required this.body14Semi,
    required this.button17,
    required this.button15,
    required this.link,
    required this.input17,
    required this.input17Semi,
    required this.input21Semi,
    required this.input24Semi,
    required this.chip,
    required this.dock,
    required this.talkBubble,
  });

  final TextStyle script50;
  final TextStyle script44;
  final TextStyle script38;
  final TextStyle script34;
  final TextStyle title24;
  final TextStyle title21;
  final TextStyle title18;
  final TextStyle stat26;
  final TextStyle amount34;
  final TextStyle body16;
  final TextStyle body15;
  final TextStyle body15Medium;
  final TextStyle body15Semi;
  final TextStyle body14;
  final TextStyle body14Semi;
  final TextStyle button17;
  final TextStyle button15;
  final TextStyle link;
  final TextStyle input17;
  final TextStyle input17Semi;
  final TextStyle input21Semi;
  final TextStyle input24Semi;
  final TextStyle chip;
  final TextStyle dock;
  final TextStyle talkBubble;

  static final AuroraTextStyles standard = AuroraTextStyles(
    script50: auroraScript(fontSize: 50, height: 1.05),
    script44: auroraScript(fontSize: 44, height: 1.1),
    script38: auroraScript(fontSize: 38, height: 1.1),
    script34: auroraScript(fontSize: 34, height: 1.1),
    title24: auroraSans(fontSize: 24, fontWeight: FontWeight.w600, height: 1.2),
    title21: auroraSans(
      fontSize: 21,
      fontWeight: FontWeight.w600,
      height: 1.25,
    ),
    title18: auroraSans(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    stat26: auroraSans(fontSize: 26, fontWeight: FontWeight.w600, height: 1.2),
    amount34: auroraSans(
      fontSize: 34,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    body16: auroraSans(fontSize: 16, height: 1.35),
    body15: auroraSans(fontSize: 15, height: 1.35),
    body15Medium: auroraSans(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      height: 1.35,
    ),
    body15Semi: auroraSans(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    body14: auroraSans(fontSize: 14, height: 1.35),
    body14Semi: auroraSans(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    button17: auroraSans(
      fontSize: 17,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    button15: auroraSans(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    link: auroraSans(fontSize: 16, fontWeight: FontWeight.w600, height: 1.35),
    input17: auroraSans(fontSize: 17, height: 1.35),
    input17Semi: auroraSans(
      fontSize: 17,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    input21Semi: auroraSans(
      fontSize: 21,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    input24Semi: auroraSans(
      fontSize: 24,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    chip: auroraSans(fontSize: 15, fontWeight: FontWeight.w500, height: 1.35),
    dock: auroraSans(fontSize: 15, fontWeight: FontWeight.w600, height: 1.2),
    talkBubble: auroraSans(fontSize: 17, height: 1.55),
  );

  static AuroraTextStyles lerp(
    AuroraTextStyles a,
    AuroraTextStyles b,
    double t,
  ) {
    TextStyle s(TextStyle x, TextStyle y) => TextStyle.lerp(x, y, t)!;
    return AuroraTextStyles(
      script50: s(a.script50, b.script50),
      script44: s(a.script44, b.script44),
      script38: s(a.script38, b.script38),
      script34: s(a.script34, b.script34),
      title24: s(a.title24, b.title24),
      title21: s(a.title21, b.title21),
      title18: s(a.title18, b.title18),
      stat26: s(a.stat26, b.stat26),
      amount34: s(a.amount34, b.amount34),
      body16: s(a.body16, b.body16),
      body15: s(a.body15, b.body15),
      body15Medium: s(a.body15Medium, b.body15Medium),
      body15Semi: s(a.body15Semi, b.body15Semi),
      body14: s(a.body14, b.body14),
      body14Semi: s(a.body14Semi, b.body14Semi),
      button17: s(a.button17, b.button17),
      button15: s(a.button15, b.button15),
      link: s(a.link, b.link),
      input17: s(a.input17, b.input17),
      input17Semi: s(a.input17Semi, b.input17Semi),
      input21Semi: s(a.input21Semi, b.input21Semi),
      input24Semi: s(a.input24Semi, b.input24Semi),
      chip: s(a.chip, b.chip),
      dock: s(a.dock, b.dock),
      talkBubble: s(a.talkBubble, b.talkBubble),
    );
  }
}

/// The single theme extension carrying Aurora's colours, radii and type.
@immutable
class AuroraTheme extends ThemeExtension<AuroraTheme> {
  // The default text styles are built with font variations, so they cannot be
  // const; the instance is still immutable.
  // ignore: prefer_const_constructors_in_immutables
  AuroraTheme({
    required this.colors,
    AuroraRadii? radii,
    AuroraTextStyles? text,
  }) : radii = radii ?? const AuroraRadii(),
       text = text ?? AuroraTextStyles.standard;

  final AuroraColors colors;
  final AuroraRadii radii;
  final AuroraTextStyles text;

  static final AuroraTheme light = AuroraTheme(colors: AuroraColors.light);
  static final AuroraTheme dark = AuroraTheme(colors: AuroraColors.dark);

  /// The extension from [context], or a sensible fallback if the app has not
  /// installed it yet.
  static AuroraTheme of(BuildContext context) {
    registerAuroraFontLicenses();
    final AuroraTheme? found = Theme.of(context).extension<AuroraTheme>();
    if (found != null) {
      return found;
    }
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  // Convenience colour getters so callers can write `AuroraTheme.of(context).card`.
  Color get ground => colors.ground;
  Color get card => colors.card;
  Color get soft => colors.soft;
  Color get ink => colors.ink;
  Color get pill => colors.pill;
  Color get onpill => colors.onpill;
  Color get pill2 => colors.pill2;
  Color get onmute => colors.onmute;
  Color get bar => colors.bar;
  Color get mute => colors.mute;
  Color get mute2 => colors.mute2;
  Color get mute3 => colors.mute3;
  Color get mid => colors.mid;
  Color get link => colors.link;
  Color get track => colors.track;
  Color get blue => colors.blue;
  Color get peach => colors.peach;
  Color get money => colors.money;
  Color get moneyInk => colors.moneyInk;
  Color get redsoft => colors.redsoft;
  Color get redink => colors.redink;
  Color get red => colors.red;
  Color get chip => colors.chip;
  Color get plate => colors.plate;
  Color get undo => colors.undo;
  Color get line => colors.line;
  Color get blob => colors.blob;
  Color get pale => colors.pale;
  Color get gtext => colors.gtext;
  Color get rest => colors.rest;
  Color get glass => colors.glass;
  Color get edge => colors.edge;
  Color get accent => colors.accent;
  Color get wave => colors.wave;
  Color get actionBlue => colors.actionBlue;
  Color get orange => colors.orange;
  Color get lime => colors.lime;
  Color get green => colors.green;
  Color get switchOff => colors.switchOff;
  Color get boxEdge => colors.boxEdge;

  @override
  AuroraTheme copyWith({
    AuroraColors? colors,
    AuroraRadii? radii,
    AuroraTextStyles? text,
  }) {
    return AuroraTheme(
      colors: colors ?? this.colors,
      radii: radii ?? this.radii,
      text: text ?? this.text,
    );
  }

  @override
  AuroraTheme lerp(covariant AuroraTheme? other, double t) {
    if (other == null) {
      return this;
    }
    return AuroraTheme(
      colors: AuroraColors.lerp(colors, other.colors, t),
      radii: AuroraRadii.lerp(radii, other.radii, t),
      text: AuroraTextStyles.lerp(text, other.text, t),
    );
  }
}

/// Ready-made [ThemeData] values using [AuroraTheme].
abstract final class AuroraThemeData {
  static ThemeData light({AuroraLook look = AuroraLook.aurora}) => _build(
    Brightness.light,
    AuroraTheme(colors: look.colors(Brightness.light)),
  );

  static ThemeData dark({AuroraLook look = AuroraLook.aurora}) => _build(
    Brightness.dark,
    AuroraTheme(colors: look.colors(Brightness.dark)),
  );

  static ThemeData of(
    Brightness brightness, {
    AuroraLook look = AuroraLook.aurora,
  }) => brightness == Brightness.dark ? dark(look: look) : light(look: look);

  static ThemeData _build(Brightness brightness, AuroraTheme ext) {
    registerAuroraFontLicenses();
    final AuroraColors c = ext.colors;
    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: c.accent,
      onPrimary: c.white,
      secondary: c.link,
      onSecondary: c.white,
      error: c.red,
      onError: c.white,
      surface: c.card,
      onSurface: c.ink,
      surfaceContainerHighest: c.soft,
      onSurfaceVariant: c.mute,
      outline: c.line,
      outlineVariant: c.track,
      shadow: c.black,
      scrim: c.black,
      inverseSurface: c.pill,
      onInverseSurface: c.onpill,
      inversePrimary: c.pill2,
    );
    return ThemeData(
      brightness: brightness,
      useMaterial3: true,
      fontFamily: AuroraFonts.sans,
      scaffoldBackgroundColor: c.ground,
      canvasColor: c.ground,
      colorScheme: scheme,
      splashFactory: NoSplash.splashFactory,
      splashColor: const Color(0x00000000),
      highlightColor: const Color(0x00000000),
      hoverColor: const Color(0x00000000),
      dividerColor: c.track,
      disabledColor: c.mute3,
      textTheme: TextTheme(
        bodyLarge: ext.text.body16,
        bodyMedium: ext.text.body16,
        bodySmall: ext.text.body14,
        titleLarge: ext.text.title21,
        titleMedium: ext.text.title18,
        labelLarge: ext.text.button17,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.accent,
        selectionColor: c.accent.withValues(alpha: 0.25),
        selectionHandleColor: c.accent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.card,
        modalBackgroundColor: c.card,
        elevation: 0,
        modalElevation: 0,
        clipBehavior: Clip.antiAlias,
        showDragHandle: false,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(ext.radii.r32),
          ),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[ext],
    );
  }
}
