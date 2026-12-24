/// The routes that open on top of the tabs, without the dock: Talk, Photo,
/// Agenda, Habits, Settings and Analytics. Each one gets a Scaffold here.
library;

import 'package:aurora/shell/shell_actions.dart';
import 'package:aurora/shell/shell_tab.dart';
import 'package:aurora/ui/food/barcode/barcode_scan_page.dart';
import 'package:aurora/ui/insights/analytics_pane.dart';
import 'package:aurora/ui/money/wishlist_page.dart';
import 'package:aurora/ui/habits/habits_page.dart';
import 'package:aurora/ui/photo/photo_page.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/ui/today/agenda_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Talk. Opening it focuses the box and never starts the microphone.
class TalkRoute extends ConsumerWidget {
  const TalkRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShellActions a = ShellActions(context, ref);
    return Scaffold(
      body: TalkPage(
        onBack: a.back,
        onOpenCamera: a.openPhoto,
        onOpenKeys: () => a.openSettings(pane: 'keys'),
        onOpenMemory: () => a.openSettings(pane: 'mem'),
        onEdit: a.editCard,
      ),
    );
  }
}

/// Photo of food or a receipt.
class PhotoRoute extends ConsumerWidget {
  const PhotoRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShellActions a = ShellActions(context, ref);
    return Scaffold(
      body: PhotoPage(
        onClose: a.back,
        onOpenKeys: () => a.openSettings(pane: 'keys'),
        onOpenTalk: () => a.openTalk(),
        onAdded: () {
          // Read the notifier first: the route is gone after the pop.
          ref.read(shellTabProvider.notifier).select(ShellTabIndex.food);
          a.back();
        },
      ),
    );
  }
}

/// Barcode scan for packaged food.
class BarcodeRoute extends ConsumerWidget {
  const BarcodeRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShellActions a = ShellActions(context, ref);
    return Scaffold(body: BarcodeScanPage(onClose: a.back));
  }
}

/// The day's agenda.
class AgendaRoute extends ConsumerWidget {
  const AgendaRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShellActions a = ShellActions(context, ref);
    return Scaffold(
      body: AgendaPage(
        onBack: a.back,
        onOpenCalendars: () => a.openSettings(pane: 'cal'),
        onSyncNow: a.syncCalendarsNow,
      ),
    );
  }
}

/// Habits, as a full page.
class HabitsRoute extends ConsumerWidget {
  const HabitsRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShellActions a = ShellActions(context, ref);
    return Scaffold(body: HabitsPage(onBack: a.back));
  }
}

/// Settings, opened at [pane] when given.
class SettingsRoute extends ConsumerWidget {
  const SettingsRoute({super.key, this.pane});

  final String? pane;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShellActions a = ShellActions(context, ref);
    return Scaffold(
      body: SettingsPage(
        onBack: a.back,
        initialPane: pane,
        analyticsBuilder: (VoidCallback onBack) =>
            AnalyticsPane(onBack: onBack),
      ),
    );
  }
}

/// The Wishlist page inside Money.
class WishlistRoute extends ConsumerWidget {
  const WishlistRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShellActions a = ShellActions(context, ref);
    return Scaffold(body: WishlistPage(onBack: a.back));
  }
}

/// Analytics, on its own.
class AnalyticsRoute extends ConsumerWidget {
  const AnalyticsRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShellActions a = ShellActions(context, ref);
    return Scaffold(body: AnalyticsPane(onBack: a.back));
  }
}
