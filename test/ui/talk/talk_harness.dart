/// The Talk test harness: pumps the page with fake services, the fixed clock
/// and the light or dark theme, at a chosen text scale and size.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/platform/voice/voice.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import 'fakes.dart';

final class _NormalRinger implements RingerModeReader {
  const _NormalRinger();

  @override
  Future<RingerMode> read() async => RingerMode.normal;
}

class TalkHarness {
  TalkHarness(this.env, this.assistant, this.voice, {this.ringer});

  final Env env;
  final FakeAssistant assistant;
  final FakeVoice voice;
  final RingerModeReader? ringer;
  int backs = 0;
  int cameras = 0;
  int keys = 0;
  int memories = 0;
  final List<CardEntry> edits = <CardEntry>[];

  Widget app({
    Brightness brightness = Brightness.light,
    double scale = 1,
    double keyboard = 0,
    bool reduceMotion = false,
    bool highContrast = false,
    bool screenReader = false,
    AuroraLook look = AuroraLook.aurora,
    EdgeInsets padding = EdgeInsets.zero,
  }) {
    return ProviderScope(
      key: UniqueKey(),
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
        assistantProvider.overrideWithValue(assistant),
        voiceProvider.overrideWithValue(voice),
        ringerModeProvider.overrideWithValue(ringer ?? const _NormalRinger()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AuroraThemeData.of(brightness, look: look),
        builder: (BuildContext context, Widget? child) {
          final MediaQueryData mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              textScaler: TextScaler.linear(scale),
              viewInsets: keyboard > 0
                  ? EdgeInsets.only(bottom: keyboard)
                  : mq.viewInsets,
              padding: padding,
              viewPadding: padding,
              disableAnimations: reduceMotion,
              highContrast: highContrast,
              accessibleNavigation: screenReader,
            ),
            child: child!,
          );
        },
        home: TalkPage(
          onBack: () => backs++,
          onOpenCamera: () => cameras++,
          onOpenKeys: () => keys++,
          onOpenMemory: () => memories++,
          onEdit: edits.add,
        ),
      ),
    );
  }
}

Future<TalkHarness> pumpTalk(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  double keyboard = 0,
  bool reduceMotion = false,
  bool highContrast = false,
  bool screenReader = false,
  AuroraLook look = AuroraLook.aurora,
  EdgeInsets padding = EdgeInsets.zero,
  Size size = const Size(390, 844),
  RingerModeReader? ringer,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env();
  addTearDown(env.close);
  final FakeAssistant assistant = FakeAssistant();
  addTearDown(assistant.close);
  final FakeVoice voice = FakeVoice();
  addTearDown(voice.close);
  final TalkHarness h = TalkHarness(env, assistant, voice, ringer: ringer);
  await tester.pumpWidget(
    h.app(
      brightness: brightness,
      scale: scale,
      keyboard: keyboard,
      reduceMotion: reduceMotion,
      highContrast: highContrast,
      screenReader: screenReader,
      look: look,
      padding: padding,
    ),
  );
  await tester.pumpAndSettle();
  return h;
}

/// Lets a toast appear without fast-forwarding past its five seconds.
Future<void> flushTalk(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}
