/// Providers for the barcode screen. The camera, permission, lookup and typed
/// products all sit behind interfaces so tests use fakes.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../../../app_providers.dart';
import '../../../platform/barcode/barcode.dart';

/// The live camera, one per app. The page stops it when it closes; the
/// provider disposes it with the app container, so reopening the page gets a
/// camera that can start again.
final barcodeCameraProvider = Provider<BarcodeCamera>((ref) {
  final BarcodeCamera camera = MobileScannerBarcodeCamera();
  ref.onDispose(() => unawaited(camera.dispose()));
  return camera;
});

/// Camera permission, asked only when the page opens.
final barcodePermissionsProvider = Provider<BarcodePermissions>(
  (ref) => const HandlerBarcodePermissions(),
);

/// The Open Food Facts lookup, one HTTP client for the app.
final barcodeLookupProvider = Provider<BarcodeLookup>((ref) {
  final http.Client client = http.Client();
  ref.onDispose(client.close);
  return OpenFoodFactsLookup(client: client);
});

/// The installed app version, for the lookup's User-Agent.
final appVersionProvider = FutureProvider<String>((ref) async {
  try {
    return (await PackageInfo.fromPlatform()).version;
  } catch (_) {
    return '0.0.0';
  }
});

/// The products the user typed in, in the settings table.
final knownFoodProductsProvider = Provider<KnownFoodProducts>(
  (ref) => KnownFoodProducts(ref.watch(settingsRepositoryProvider)),
);

/// Lookups already made while the app is open.
final barcodeMemoryProvider = Provider<BarcodeMemory>((ref) => BarcodeMemory());
