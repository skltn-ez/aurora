/// The warning on Today when notifications are off: without them no reminder
/// can ring, and nothing else in the app would show it.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../platform/reminders/reminders.dart'
    show NotificationAccess, remindersFailed;
import '../../platform/timers/timers.dart' show timersFailed;
import '../settings/settings_services.dart';
import '../shared/shared.dart';

/// Shows nothing while notifications are on or the answer is unknown.
class RemindersOffCard extends ConsumerStatefulWidget {
  const RemindersOffCard({super.key});

  @override
  ConsumerState<RemindersOffCard> createState() => _RemindersOffCardState();
}

class _RemindersOffCardState extends ConsumerState<RemindersOffCard>
    with WidgetsBindingObserver {
  NotificationAccess _access = NotificationAccess.unknown;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    remindersFailed.addListener(_failedChanged);
    timersFailed.addListener(_failedChanged);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    remindersFailed.removeListener(_failedChanged);
    timersFailed.removeListener(_failedChanged);
    super.dispose();
  }

  void _failedChanged() {
    if (mounted) setState(() {});
  }

  // The system prompt and the settings screen both end in a resume.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final NotificationAccess now = await ref
          .read(remindersPortProvider)
          .notificationAccess();
      if (mounted) setState(() => _access = now);
    } catch (_) {
      // Unknown: never warn about something that may be fine.
    }
  }

  Future<void> _allow() async {
    if (_busy) return;
    setState(() => _busy = true);
    final RemindersPort port = ref.read(remindersPortProvider);
    try {
      final NotificationAccess now = _access == NotificationAccess.denied
          ? await port.requestNotifications()
          : _access;
      // Android no longer shows its question after two refusals.
      if (now == NotificationAccess.permanentlyDenied) {
        await port.openSettings();
      }
    } catch (_) {
      // The card stays, so the user can try again.
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final bool off =
        _access == NotificationAccess.denied ||
        _access == NotificationAccess.permanentlyDenied;
    final bool failed = remindersFailed.value || timersFailed.value;
    if (!off && !failed) return const SizedBox.shrink();
    final bool onlyTimers = timersFailed.value && !remindersFailed.value;
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AuroraCard(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    onlyTimers ? "Timers can't ring" : "Reminders can't ring",
                    style: theme.text.body16.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c.redink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    off
                        ? 'Notifications are off for Aurora.'
                        : "Aurora couldn't set them on this phone. Close "
                              'Aurora and open it again.',
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                ],
              ),
            ),
            if (off) const SizedBox(width: 12),
            if (off)
              AuroraPressable(
                onTap: _busy ? null : _allow,
                enabled: !_busy,
                semanticLabel: 'Allow notifications',
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: c.ink,
                    borderRadius: BorderRadius.circular(theme.radii.r24),
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      'Allow',
                      style: theme.text.body15.copyWith(
                        fontWeight: FontWeight.w600,
                        color: c.card,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
