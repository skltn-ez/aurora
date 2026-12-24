/// The words the Aurora online row, pane and sheets use. Every sentence
/// here is taken from the design's `net` and `netForm` blocks, with the
/// problems that have no board added in the same plain voice.
library;

import '../../../online/online_ports.dart';
import '../settings_format.dart';
import '../settings_list.dart' show SettingsTone;

/// The Settings list row's short state.
String onlineStateLabel(OnlineState s) => switch (s.stage) {
  OnlineStage.off => s.copyKept ? 'Off, online copy kept' : 'Off',
  OnlineStage.moving => 'Uploading',
  OnlineStage.synced => 'In sync',
  OnlineStage.waiting =>
    s.waiting == 1 ? '1 change waiting' : '${s.waiting} changes waiting',
  OnlineStage.failing => "Couldn't sync",
  OnlineStage.signedOut => "Couldn't sync",
};

/// The Settings list row's tone.
SettingsTone onlineStateTone(OnlineState s) => switch (s.stage) {
  OnlineStage.off => SettingsTone.normal,
  OnlineStage.failing || OnlineStage.signedOut => SettingsTone.bad,
  _ => SettingsTone.link,
};

/// Whether the online copy is in use or waiting to be turned back on.
bool onlineInUse(OnlineState s) => s.stage != OnlineStage.off;

/// The pane's switch subtitle.
String onlineToggleSub(OnlineState s, DateTime now) {
  if (s.stage == OnlineStage.off) {
    return 'Open Aurora anywhere, even when this phone is off';
  }
  if (s.stage == OnlineStage.moving) return 'Uploading';
  if (s.stage == OnlineStage.synced) {
    final DateTime? last = s.lastSynced;
    if (last == null) return 'In sync';
    return 'In sync, ${agoLabel(last, now)}';
  }
  final DateTime? last = s.lastSynced;
  if (last == null) return 'Not synced yet';
  return 'Last synced ${onlineClock(last)}';
}

String onlineClock(DateTime when) {
  final DateTime local = when.toLocal();
  return settingsClock(local.hour * 60 + local.minute);
}

/// The note under the pane.
String onlinePaneNote(OnlineState s) {
  if (onlineInUse(s)) {
    return 'Changes go both ways. If the same thing was changed in two '
        'places, the latest one wins.';
  }
  if (s.copyKept) {
    return 'Your online copy is still there, and still locked. Turn this '
        'on to use it again.';
  }
  return 'Nothing has been uploaded.';
}

/// The heading of the card while a move is running.
String onlineMovingHead(OnlineMove? move) => switch (move) {
  OnlineMove.firstUpload => 'Locking and uploading',
  OnlineMove.newPassphrase => 'Locking with your new passphrase',
  OnlineMove.joining => 'Getting your things',
  null => 'Locking and uploading',
};

/// The paragraph of the card while a move is running.
String onlineMovingSub(OnlineMove? move) => move == OnlineMove.newPassphrase
    ? 'Everything is locked again and uploaded. Browsers ask for the new '
          'passphrase after this. If Aurora closes, it carries on next time '
          'you open it.'
    : 'You can leave this page. If Aurora closes, it carries on next time '
          'you open it.';

/// "3 changes are waiting on this phone. They'll sync by themselves when
/// you're back online."
String onlineWaitingText(int changes) => changes == 1
    ? "1 change is waiting on this phone. It'll sync by itself when "
          "you're back online."
    : "$changes changes are waiting on this phone. They'll sync by "
          "themselves when you're back online.";

/// "The online service didn't answer. 3 changes are safe on this phone,
/// and I'll keep trying."
String onlineFailingText(int changes) => changes == 1
    ? "The online service didn't answer. 1 change is safe on this phone, "
          "and I'll keep trying."
    : "The online service didn't answer. $changes changes are safe on this "
          "phone, and I'll keep trying.";

/// Every error the sheet or sheet-less flows can show.
String onlineProblemText(OnlineProblem problem) => switch (problem) {
  OnlineProblem.offline => "You're offline. Try again when you have internet.",
  OnlineProblem.service =>
    "The online service didn't answer. Try again in a moment.",
  OnlineProblem.wrongLogin => "That email and password don't match.",
  OnlineProblem.notConfirmed => 'Open the link in the email first.',
  OnlineProblem.closed => 'New logins are switched off.',
  OnlineProblem.tooManyTries =>
    'Too many tries. Wait a few minutes, then try again.',
  OnlineProblem.wrongPassphrase =>
    "That passphrase didn't open it. Capitals and spaces count.",
  OnlineProblem.samePassword =>
    'This is your login password. Pick something else, because the password '
        'is sent when you sign in and the passphrase never is.',
  OnlineProblem.signedOut => "You're signed out. Sign in to sync again.",
  OnlineProblem.newerApp =>
    'This copy was made by a newer Aurora. Update this one first.',
  OnlineProblem.clock =>
    "This phone's date or time is wrong. Set it right first.",
};

/// "Last synced yesterday at 9:40 pm. What should happen on this phone?"
String onlineJoinSub(DateTime? synced, DateTime now) {
  final String when = _copyWhen(synced, now);
  if (when.isEmpty) return 'What should happen on this phone?';
  return 'Last synced $when. What should happen on this phone?';
}

String _copyWhen(DateTime? synced, DateTime now) {
  if (synced == null) return '';
  final DateTime local = synced.toLocal();
  final DateTime day = DateTime(local.year, local.month, local.day);
  final DateTime today = DateTime(now.year, now.month, now.day);
  final int minutes = local.hour * 60 + local.minute;
  final String hour = minutes ~/ 60 == 0
      ? '12'
      : (minutes ~/ 60 > 12 ? '${(minutes ~/ 60) - 12}' : '${minutes ~/ 60}');
  final String clock =
      '$hour:${(minutes % 60).toString().padLeft(2, '0')} '
      '${minutes ~/ 60 < 12 ? 'am' : 'pm'}';
  if (day == today) return 'today at $clock';
  if (day == today.subtract(const Duration(days: 1))) {
    return 'yesterday at $clock';
  }
  const List<String> weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return 'on ${weekdays[local.weekday - 1]} at $clock';
}

/// "Used 5 minutes ago", "Used yesterday, 9:40 pm".
String onlineDeviceSeen(DateTime seen, DateTime now) =>
    'Used ${agoLabel(seen, now)}';

/// The join copy's two choices, without turning on the second tap.
const String onlineJoinTogetherText =
    "Together keeps what's here and adds what's online. If something is in "
    'both, the latest one wins.';

const String onlineJoinReplaceText =
    "This removes the tasks, habits, meals and money on this phone now. "
    "You can't undo it.";
