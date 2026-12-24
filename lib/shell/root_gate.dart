/// The root page of the router. Shows the Welcome flow until it has been
/// finished, then the tab shell. Starts background work after the first
/// frame and routes reminder taps.
library;

import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/online/phone/online_phone.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/platform/timers/timers.dart';
import 'package:aurora/shell/reminder_taps.dart';
import 'package:aurora/shell/shell_actions.dart';
import 'package:aurora/shell/services.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/shell/shell_screen.dart';
import 'package:aurora/shell/shell_tab.dart';
import 'package:aurora/ui/welcome/welcome_flow.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Whether the Welcome flow is finished, or null while settings load.
bool? welcomeDoneOf(AsyncValue<Map<String, Setting>> settings) {
  final Map<String, Setting>? all = settings.value;
  if (all == null) return null;
  return SettingsRepository.boolOf(all, ShellKeys.welcomeDone);
}

class RootGate extends ConsumerStatefulWidget {
  const RootGate({super.key});

  @override
  ConsumerState<RootGate> createState() => _RootGateState();
}

class _RootGateState extends ConsumerState<RootGate> {
  AppLifecycleListener? _lifecycle;
  StreamSubscription<ReminderPayload>? _taps;
  StreamSubscription<TimerPayload>? _timerTaps;
  AuroraServices? _services;
  OnlinePhone? _online;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // The first frame paints before any service starts.
    WidgetsBinding.instance.addPostFrameCallback((_) => _startServices());
  }

  void _startServices() {
    if (_started || !mounted) return;
    _started = true;
    final ShellEnv env = ref.read(shellEnvProvider);
    final AuroraServices services = env.services;
    _services = services;
    final OnlineAccount? online = ref.read(onlineAccountProvider);
    if (online is OnlinePhone) {
      final OnlinePhone phone = online as OnlinePhone;
      _online = phone;
      unawaited(phone.start());
    }
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(services.resume());
        unawaited(_online?.resume());
      },
      onPause: () {
        unawaited(services.pause());
        _online?.pause();
      },
    );
    _taps = services.reminders.taps.listen(_onReminderTap);
    _timerTaps = services.timers.taps.listen((_) => _onTimerTap());
    unawaited(services.start());
  }

  /// A tap can arrive before settings have loaded (it may be the tap that
  /// launched the app), so wait for them rather than dropping it.
  void _onReminderTap(ReminderPayload payload) {
    unawaited(_openWhenReady(payload));
  }

  Future<void> _openWhenReady(ReminderPayload payload) async {
    final Map<String, Setting> all = await ref.read(settingsProvider.future);
    if (!mounted) return;
    // A reminder cannot be open over the Welcome flow.
    if (SettingsRepository.boolOf(all, ShellKeys.welcomeDone) != true) return;
    // The shell's Scaffold mounts in the frame after settings load; a toast
    // needs it, so wait for that frame.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await openReminder(context, ref, payload);
  }

  /// A timer notification body tap opens Talk, after the same wait for
  /// settings and the first frame as a reminder tap.
  void _onTimerTap() {
    unawaited(_openTalkWhenReady());
  }

  Future<void> _openTalkWhenReady() async {
    final Map<String, Setting> all = await ref.read(settingsProvider.future);
    if (!mounted) return;
    if (SettingsRepository.boolOf(all, ShellKeys.welcomeDone) != true) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (GoRouterState.of(context).uri.path == '/talk') return;
    ShellActions(context, ref).openTalk();
  }

  Future<void> _finishWelcome() =>
      ref.read(settingsRepositoryProvider).setBool(ShellKeys.welcomeDone, true);

  @override
  void dispose() {
    _taps?.cancel();
    _timerTaps?.cancel();
    unawaited(_services?.dispose());
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<Map<String, Setting>> settings = ref.watch(
      settingsProvider,
    );
    ref.listen<AsyncValue<Map<String, Setting>>>(settingsProvider, (
      AsyncValue<Map<String, Setting>>? before,
      AsyncValue<Map<String, Setting>> after,
    ) {
      // "Delete everything" starts the first run again: leave every route.
      final bool? wasDone = before == null ? null : welcomeDoneOf(before);
      if (wasDone == true && welcomeDoneOf(after) == false) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(shellTabProvider.notifier).select(ShellTabIndex.today);
          GoRouter.of(context).go('/');
        });
      }
    });
    if (settings.isLoading) return const SizedBox.expand();
    if (welcomeDoneOf(settings) == false) {
      return Scaffold(body: WelcomeFlow(onDone: _finishWelcome));
    }
    return const ShellScreen();
  }
}
