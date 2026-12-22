import 'package:material_ui/material_ui.dart';

import 'router.dart';

/// Root widget for Aurora.
class AuroraApp extends StatelessWidget {
  const AuroraApp({super.key});

  /// The design's light ground color.
  static const Color lightGround = Color(0xFFECEDF0);

  /// The design's dark ground color.
  static const Color darkGround = Color(0xFF0D0E10);

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Aurora',
      debugShowCheckedModeBanner: false,
      routerConfig: auroraRouter,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: lightGround,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: darkGround,
      ),
    );
  }
}
