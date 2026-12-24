/// The online part of the 6-hourly background run: one short sync when the
/// app's engine is not alive, never longer than a minute.
library;

import '../../data/data.dart';
import '../online_config.dart';
import 'engine_port.dart';
import 'native_kdf.dart';
import 'online_store.dart';
import 'phone_online_account.dart';

/// Runs one background sync. Skips when the app's engine answers on its
/// port. A failed sync is swallowed: reminders and check-ins matter more.
Future<void> syncOnlineInBackground({
  required AuroraDatabase db,
  required AppClock clock,
  OnlineSecretStore? store,
  String? deviceName,
  bool? configured,
  String? baseUrl,
  String? publicKey,
  String? address,
  Duration budget = const Duration(seconds: 60),
  Future<bool> Function()? appEngineAlive,
  PhoneOnlineAccount Function()? accountFactory,
}) async {
  if (!(configured ?? onlineConfigured)) return;
  if (await (appEngineAlive ?? onlineEngineAlive)()) return;
  final PhoneOnlineAccount account =
      accountFactory?.call() ??
      PhoneOnlineAccount(
        db: db,
        clock: clock,
        store: store ?? const FlutterOnlineSecretStore(),
        deviceName: deviceName ?? await onlineDeviceName(),
        kdf: const NativeKdf(),
        baseUrl: baseUrl,
        publicKey: publicKey,
        address: address,
        announceEngine: false,
      );
  try {
    await account.syncInBackground().timeout(budget, onTimeout: () {});
  } catch (_) {
    // A failed sync must never cost a reminder or a check-in.
  } finally {
    await account.dispose();
  }
}
