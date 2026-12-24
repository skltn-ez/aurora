/// The tab shell: four pages kept alive under the floating dock. Back on a
/// tab other than Today goes to Today first; back on Today leaves the app.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/shell/shell_actions.dart';
import 'package:aurora/shell/shell_tab.dart';
import 'package:aurora/shell/tab_pages.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The four dock tabs with the dock over them.
class ShellScreen extends ConsumerWidget {
  const ShellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int tab = ref.watch(shellTabProvider);
    final ShellActions actions = ShellActions(context, ref);
    final Map<String, Setting> all =
        ref.watch(settingsProvider).value ?? const <String, Setting>{};
    final AuroraFaceKind face = AuroraFaceKind.fromId(
      SettingsRepository.stringOf(all, SettingKeys.assistantFace),
    );
    return PopScope(
      canPop: tab == ShellTabIndex.today,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) actions.selectTab(ShellTabIndex.today);
      },
      child: Scaffold(
        body: Stack(
          children: <Widget>[
            Positioned.fill(
              child: ShellTabs(
                index: tab,
                pages: <Widget>[
                  TodayTab(actions: actions),
                  FoodTab(actions: actions),
                  MoneyTab(actions: actions),
                  InsightsTab(actions: actions),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 12),
                child: AuroraDock(
                  selectedIndex: tab,
                  onTabSelected: actions.selectTab,
                  onTalk: () => actions.openTalk(listen: true),
                  face: face,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows one page and keeps all of them built, so each tab keeps its scroll
/// position and its state. Hidden tabs are not drawn and get no animation.
class ShellTabs extends StatelessWidget {
  const ShellTabs({super.key, required this.index, required this.pages});

  final int index;
  final List<Widget> pages;

  @override
  Widget build(BuildContext context) {
    // The same slide as the other switchers, from the tapped side, with every
    // page kept alive.
    return AuroraPageSwitcher(
      index: index,
      keepAlive: true,
      itemCount: pages.length,
      itemBuilder: (BuildContext context, int i) => pages[i],
    );
  }
}
