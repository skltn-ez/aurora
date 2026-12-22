/// Reads who can read a photo right now, and gates the camera and receipt
/// entry points: with a reader the flow opens, without one the "I can't read
/// photos yet" sheet does.
library;

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../settings/keys_pane.dart' show kPreferredAgentSetting;
import '../settings/settings_services.dart';
import 'no_photo_reader_sheet.dart';
import 'photo_reader.dart';

/// One fresh check for a service that reads photos. Returns its display name,
/// or null when nobody can read photos now.
typedef PhotoReaderLookup = Future<String?> Function();

/// The saved own (OpenAI-compatible) services, as screens see them. The shell
/// overrides this with the real store; without it there are none.
final savedOwnServicesProvider =
    Provider<Future<List<OwnServiceView>> Function()>(
      (ref) =>
          () async => const <OwnServiceView>[],
    );

/// Reads the photo reader fresh on every call: settings, saved keys and own
/// services as they are now. Any failure counts as no reader.
final photoReaderProvider = Provider<PhotoReaderLookup>((ref) {
  return () async {
    try {
      final SettingsRepository settings = ref.read(settingsRepositoryProvider);
      final KeyStore keys = ref.read(keyStoreProvider);
      final Future<List<OwnServiceView>> Function() own = ref.read(
        savedOwnServicesProvider,
      );
      final String agent =
          await settings.getString(kPreferredAgentSetting) ?? 'builtin';
      final bool keyFallback = await settings.getBool(
        SettingKeys.keyFallback,
        fallback: true,
      );
      final Map<String, String> saved = await keys.savedKeys();
      final List<OwnServiceView> ownServices = await own();
      return photoReaderName(
        agent: agent,
        savedKeys: saved.keys.toSet(),
        keyFallback: keyFallback,
        own: ownServices,
      );
    } catch (_) {
      return null;
    }
  };
});

/// Blocks a second camera or receipt tap while the first is still checking.
final photoEntryGateProvider = Provider<PhotoEntryGate>(
  (ref) => PhotoEntryGate(),
);

final class PhotoEntryGate {
  bool busy = false;
}

/// Checks the photo reader, then runs [proceed] or opens [showNoPhotoReaderSheet].
/// A second tap while the check is in flight does nothing.
Future<void> openPhotoEntry(
  BuildContext context,
  WidgetRef ref, {
  required NoPhotoReaderFrom from,
  required VoidCallback proceed,
  required VoidCallback onAddKey,
  required VoidCallback onOther,
}) async {
  final PhotoEntryGate gate = ref.read(photoEntryGateProvider);
  if (gate.busy) return;
  final PhotoReaderLookup lookup = ref.read(photoReaderProvider);
  gate.busy = true;
  String? reader;
  try {
    reader = await lookup();
  } catch (_) {
    reader = null;
  } finally {
    gate.busy = false;
  }
  if (!context.mounted) return;
  if (reader != null) {
    proceed();
    return;
  }
  await showNoPhotoReaderSheet(
    context,
    from: from,
    onAddKey: onAddKey,
    onOther: onOther,
  );
}
