/// Root widget for Aurora: the router, the theme setting applied at once,
/// system bars that match the theme, and text scaling capped at 200%.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/router.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The app's theme mode from the `theme` setting: 'light', 'dark', or
/// anything else (the default 'auto') for the phone's setting.
ThemeMode themeModeOf(Map<String, Setting>? all) {
  final String? value = all == null
      ? null
      : SettingsRepository.stringOf(all, SettingKeys.theme);
  return switch (value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

/// The colour theme from the `colourLook` setting. Anything unknown, or no
/// setting yet, is Aurora. It does not depend on the light or dark setting.
AuroraLook lookOf(Map<String, Setting>? all) {
  final String? value = all == null
      ? null
      : SettingsRepository.stringOf(all, SettingKeys.colourLook);
  return AuroraLook.fromId(value);
}

/// Largest text scale the app draws at.
const double kMaxTextScale = 2.0;

class AuroraApp extends ConsumerWidget {
  const AuroraApp({super.key, this.router});

  /// The router to use. Null means the app's own [auroraRouter].
  final GoRouter? router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Map<String, Setting>? all = ref.watch(settingsProvider).value;
    final ThemeMode mode = themeModeOf(all);
    final AuroraLook look = lookOf(all);
    return MaterialApp.router(
      title: 'Aurora',
      debugShowCheckedModeBanner: false,
      routerConfig: router ?? auroraRouter,
      themeMode: mode,
      theme: AuroraThemeData.light(look: look),
      darkTheme: AuroraThemeData.dark(look: look),
      builder: (BuildContext context, Widget? child) {
        final bool dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: const Color(0x00000000),
            systemNavigationBarColor: const Color(0x00000000),
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            systemNavigationBarIconBrightness: dark
                ? Brightness.light
                : Brightness.dark,
          ),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: kMaxTextScale,
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}
