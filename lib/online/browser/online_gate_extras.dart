/// Two gate cards that are not part of [OnlineGatePage]: another tab is
/// already running the engine, and a build with no online service set up.
library;

import 'package:material_ui/material_ui.dart';

import '../../ui/shared/shared.dart';
import '../../web_app/web_buttons.dart';
import 'online_browser_extra.dart';

const String kOnlineUnavailableText =
    "The online service didn't answer. Try again in a moment.";
const String kOnlineOtherTabText = 'Aurora is already open in another tab.';

class OnlineAnotherTabPage extends StatelessWidget {
  const OnlineAnotherTabPage({super.key, required this.browser});

  final OnlineTabsBrowser browser;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AuroraCard(
                radius: 32,
                padding: const EdgeInsets.all(32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 0, 24),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: AuroraFace(kind: AuroraFaceKind.smile, size: 56),
                      ),
                    ),
                    Text(
                      'Aurora',
                      style: theme.text.script38.copyWith(
                        color: c.ink,
                        fontSize: 40,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      kOnlineOtherTabText,
                      style: theme.text.body16.copyWith(
                        color: c.mute,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 18),
                    WebPillButton(
                      label: 'Use it here',
                      onPressed: () => browser.useHere(),
                      minHeight: 56,
                      fontSize: 17,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class OnlineServiceUnavailablePage extends StatelessWidget {
  const OnlineServiceUnavailablePage({super.key});

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AuroraCard(
                radius: 32,
                padding: const EdgeInsets.all(32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 0, 24),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: AuroraFace(kind: AuroraFaceKind.smile, size: 56),
                      ),
                    ),
                    Text(
                      'Welcome back',
                      style: theme.text.script38.copyWith(
                        color: c.ink,
                        fontSize: 40,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sign in with the login you made on your phone.',
                      style: theme.text.body16.copyWith(
                        color: c.mute,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 14),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.soft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 16,
                        ),
                        child: Text(
                          'Email',
                          style: theme.text.body15.copyWith(color: c.mute),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.soft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 16,
                        ),
                        child: Text(
                          'Password',
                          style: theme.text.body15.copyWith(color: c.mute),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          kOnlineUnavailableText,
                          style: theme.text.body15.copyWith(
                            color: c.red,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const WebPillButton(
                      label: 'Sign in',
                      onPressed: null,
                      minHeight: 56,
                      fontSize: 17,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
