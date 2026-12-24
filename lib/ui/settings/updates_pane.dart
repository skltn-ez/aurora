/// Settings > Updates: the status card driven by [UpdatesPort] (which
/// mirrors `lib/platform/updates`), plus the two update switches.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../../platform/updates/updates.dart';
import '../shared/shared.dart';
import 'settings_format.dart';
import 'settings_panes_a.dart';
import 'settings_providers.dart';
import 'settings_rows.dart';
import 'settings_services.dart';
import 'settings_values.dart';

String _mb(int bytes) => '${(bytes / (1024 * 1024)).round()}';

const String _releasePageUrl =
    'https://github.com/skltn-ez/aurora/releases/latest';

/// Opens an address outside the app. Injectable so widget tests can record
/// taps without touching the platform.
typedef ReleasePageLauncher = Future<bool> Function(Uri uri);

Future<bool> _openExternally(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Settings > Updates.
class UpdatesPane extends ConsumerWidget {
  const UpdatesPane({
    super.key,
    required this.v,
    this.onLeave,
    this.openReleasePage = _openExternally,
  });

  final SettingsValues v;

  /// "Not now" leaves Settings the way the design's `go('today')` does.
  final VoidCallback? onLeave;

  final ReleasePageLauncher openReleasePage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final UpdatesPort port = ref.watch(updatesPortProvider);
    final UpdateState? state = ref.watch(updateStateProvider).value;
    final AppClock clock = ref.watch(appClockProvider);

    if (!port.isAvailable) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _statusCard(
            context,
            head: 'Aurora updates',
            sub: "Checking for updates isn't available in this build yet.",
            news: const <String>[],
            main: null,
            stop: null,
          ),
          const SizedBox(height: 14),
          _switches(v),
          const SizedBox(height: 4),
          settingsPaneNote(
            'Updates come from the Aurora releases page on GitHub.',
          ),
        ],
      );
    }

    final String current = switch (state) {
      UpdateIdle(:final currentVersion) => currentVersion,
      UpdateChecking(:final currentVersion) => currentVersion,
      UpdateUpToDate(:final currentVersion) => currentVersion,
      UpdateFailed(:final currentVersion) => currentVersion,
      UpdateUnsafe(:final currentVersion) => currentVersion,
      _ => port.currentVersion,
    };

    String head;
    String sub;
    double? progress;
    List<String> news = const <String>[];
    String? mainCta;
    VoidCallback? mainGo;
    String? stopText;
    VoidCallback? stopGo;
    String? linkCta;
    VoidCallback? linkGo;

    void check() => port.checkForUpdates();

    Future<void> openRelease() async {
      try {
        await openReleasePage(Uri.parse(_releasePageUrl));
      } catch (_) {
        // No browser on this phone: the button just does nothing.
      }
    }

    switch (state) {
      case UpdateChecking():
        head = 'Checking GitHub…';
        sub = 'You have version $current';
        stopText = 'Cancel';
        stopGo = port.cancel;
      case UpdateUpToDate():
        head = "You're up to date";
        sub = 'Version $current is the newest one';
        mainCta = 'Check again';
        mainGo = check;
      case UpdateFound(:final info, :final wifiOnlyBlocked):
        final int? size = info.sizeBytes;
        head = 'Version ${info.versionName} is out';
        sub = size == null
            ? 'You have $current.'
            : 'You have $current. The download is about ${_mb(size)} MB.';
        if (wifiOnlyBlocked) {
          sub = '$sub Wi-Fi only is on, so it will wait for Wi-Fi.';
        }
        news = info.noteLines;
        mainCta = 'Download';
        mainGo = port.download;
      case UpdateDownloading(
        :final info,
        :final receivedBytes,
        :final totalBytes,
        progress: final double? fraction,
      ):
        head = 'Downloading ${info.versionName}';
        final String done = totalBytes == null
            ? '${_mb(receivedBytes)} MB'
            : '${_mb(receivedBytes)} of ${_mb(totalBytes)} MB';
        sub = done;
        progress = fraction;
        news = info.noteLines;
        stopText = 'Cancel';
        stopGo = port.cancel;
      case UpdateVerifying(:final info):
        head = 'Checking the download…';
        sub = 'Making sure it is safe to install.';
        progress = 1;
        news = info.noteLines;
      case UpdateReadyToInstall(:final info):
        head = '${info.versionName} is ready to install';
        sub = 'Your phone will ask you to confirm. Your tasks and data stay.';
        news = info.noteLines;
        mainCta = 'Install';
        mainGo = port.install;
        stopText = 'Not now';
        stopGo = onLeave;
      case UpdateNeedsPermission(:final info):
        head = 'Allow Aurora to install updates';
        sub =
            'Your phone needs this once. Turn on "Allow from this '
            'source", then come back here.';
        news = info.noteLines;
        mainCta = 'Open settings';
        mainGo = () async {
          await port.openInstallSettings();
          await port.install();
        };
        stopText = 'Not now';
        stopGo = onLeave;
      case UpdateFailed(:final reason):
        switch (reason) {
          case UpdateNoInternet():
            head = "Can't reach GitHub";
            sub =
                'Check your internet and try again. Version $current '
                'keeps working.';
          case UpdateRateLimited(:final retryAt):
            head = 'GitHub is busy right now';
            final DateTime? when = retryAt;
            if (when != null && when.isAfter(clock.now())) {
              final DateTime local = when.toLocal();
              final String time = clockText(local.hour * 60 + local.minute);
              sub = 'Try again after $time. Version $current keeps working.';
            } else {
              sub =
                  'Try again in about an hour. Version $current keeps '
                  'working.';
            }
          default:
            head = "The update check didn't work";
            sub = 'Version $current keeps working.';
        }
        mainCta = 'Try again';
        mainGo = port.retry;
        linkCta = 'Open the release page';
        linkGo = openRelease;
      case UpdateUnsafe():
        head = "This download didn't pass the safety check";
        sub =
            'It was deleted and nothing was installed. Version $current '
            'keeps working.';
        // No release page here: a file that failed the check should not be
        // installed by hand either.
        mainCta = 'Download again';
        mainGo = port.retry;
        stopText = 'Not now';
        stopGo = port.dismiss;
      case UpdateIdle(:final lastCheckedAt):
        head = 'Version $current';
        sub = lastCheckedAt == null
            ? 'Never checked'
            : 'Last checked ${agoLabel(lastCheckedAt, clock.now())}';
        mainCta = 'Check for updates';
        mainGo = check;
      case null:
        head = 'Aurora updates';
        sub = 'Version $current';
        mainCta = 'Check for updates';
        mainGo = check;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _statusCard(
          context,
          head: head,
          sub: sub,
          progress: progress,
          news: news,
          main: mainCta == null ? null : (mainCta, mainGo),
          link: linkCta == null ? null : (linkCta, linkGo),
          stop: stopText == null ? null : (stopText, stopGo),
        ),
        const SizedBox(height: 14),
        _switches(v),
        const SizedBox(height: 4),
        settingsPaneNote(
          'Updates come from the Aurora releases page on GitHub.',
        ),
      ],
    );
  }

  /// The two update switches from the design's `upd` pane rows.
  Widget _switches(SettingsValues v) {
    return SettingsRowsCard(
      children: <Widget>[
        SettingsSwitchRow(
          label: 'Check automatically',
          sub: 'Once a day',
          value: v.boolOf(SettingKeys.updateAutoCheck),
          onChanged: (bool x) => v.setBool(SettingKeys.updateAutoCheck, x),
        ),
        SettingsSwitchRow(
          label: 'Download on Wi-Fi only',
          value: v.boolOf(SettingKeys.updateWifiOnly),
          onChanged: (bool x) => v.setBool(SettingKeys.updateWifiOnly, x),
        ),
      ],
    );
  }
}

Widget _statusCard(
  BuildContext context, {
  required String head,
  required String sub,
  double? progress,
  List<String> news = const <String>[],
  (String, VoidCallback?)? main,
  (String, VoidCallback?)? link,
  (String, VoidCallback?)? stop,
}) {
  final AuroraTheme theme = AuroraTheme.of(context);
  final AuroraColors c = theme.colors;
  return AuroraCard(
    padding: const EdgeInsets.all(20),
    radius: 28,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          container: true,
          liveRegion: true,
          label: '$head. $sub',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(head, style: theme.text.title21.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              Text(sub, style: theme.text.body15.copyWith(color: c.mute)),
            ],
          ),
        ),
        if (progress != null) ...<Widget>[
          const SizedBox(height: 16),
          AuroraProgressBar(value: progress, height: 10, semanticLabel: head),
        ],
        if (news.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          Text(
            "What's new",
            style: theme.text.body16.copyWith(
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 2),
          for (final String line in news)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('•  ', style: theme.text.body15.copyWith(color: c.mute)),
                  Expanded(
                    child: Text(
                      line,
                      style: theme.text.body15.copyWith(
                        color: c.ink,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (main != null) ...<Widget>[
          const SizedBox(height: 18),
          AuroraPillButton(
            label: main.$1,
            expanded: true,
            minHeight: 52,
            onPressed: main.$2,
          ),
        ],
        if (link != null) ...<Widget>[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: AuroraPillButton(
              label: link.$1,
              kind: AuroraPillButtonKind.soft,
              minHeight: 48,
              onPressed: link.$2,
            ),
          ),
        ],
        if (stop != null) ...<Widget>[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: AuroraPillButton(
              label: stop.$1,
              kind: AuroraPillButtonKind.soft,
              minHeight: 48,
              onPressed: stop.$2,
            ),
          ),
        ],
      ],
    ),
  );
}
