import 'package:aurora/app_providers.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/helpers.dart';

/// A Settings page inside the app's theme, clock, database and online stub.
Widget onlineTestApp(
  Env env, {
  OnlineAccount? account,
  required Widget home,
  Brightness brightness = Brightness.light,
  AuroraLook look = AuroraLook.aurora,
  double textScale = 1,
  double keyboard = 0,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      if (account != null) onlineAccountProvider.overrideWithValue(account),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AuroraThemeData.of(brightness, look: look),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(textScale),
            viewInsets: mq.viewInsets.copyWith(bottom: keyboard),
          ),
          child: child!,
        );
      },
      home: Scaffold(body: home),
    ),
  );
}
