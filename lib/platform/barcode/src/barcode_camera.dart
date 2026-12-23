/// The camera and its permission behind two small ports, so widget tests
/// never open a real camera.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

/// What the page may do with the camera now.
enum CameraAccess { granted, denied, permanentlyDenied }

/// Asks for the camera. Tests use a fake that answers without the platform.
abstract interface class BarcodePermissions {
  Future<CameraAccess> status();

  /// Shows the system prompt where the OS allows it.
  Future<CameraAccess> request();

  /// Opens this app's permission page in the phone's settings.
  Future<void> openSettings();
}

/// permission_handler's camera permission.
final class HandlerBarcodePermissions implements BarcodePermissions {
  const HandlerBarcodePermissions();

  @override
  Future<CameraAccess> status() async => _state(await Permission.camera.status);

  @override
  Future<CameraAccess> request() async =>
      _state(await Permission.camera.request());

  @override
  Future<void> openSettings() async {
    await openAppSettings();
  }

  static CameraAccess _state(PermissionStatus status) {
    if (status.isGranted || status.isLimited || status.isProvisional) {
      return CameraAccess.granted;
    }
    if (status.isPermanentlyDenied || status.isRestricted) {
      return CameraAccess.permanentlyDenied;
    }
    return CameraAccess.denied;
  }
}

/// The live camera preview and its controls. Tests use a fake that records
/// start and stop and never opens hardware.
abstract interface class BarcodeCamera {
  /// Starts the preview and reports each read through [onRead].
  Future<void> start(ValueChanged<String> onRead);

  /// Stops the camera and releases it.
  Future<void> stop();

  /// Turns the torch on or off, where the phone has one.
  Future<void> setTorch(bool enabled);

  /// The preview to put on the page. A fake may return an empty box.
  Widget buildPreview(BuildContext context);

  Future<void> dispose();
}

/// mobile_scanner, limited to the four grocery barcode shapes.
final class MobileScannerBarcodeCamera implements BarcodeCamera {
  MobileScannerBarcodeCamera({MobileScannerController? controller})
    : _controller =
          controller ??
          MobileScannerController(
            autoStart: false,
            detectionSpeed: DetectionSpeed.noDuplicates,
            formats: const <BarcodeFormat>[
              BarcodeFormat.ean13,
              BarcodeFormat.ean8,
              BarcodeFormat.upcA,
              BarcodeFormat.upcE,
            ],
          );

  final MobileScannerController _controller;
  ValueChanged<String>? _onRead;
  bool _disposed = false;
  bool _torch = false;

  @override
  Widget buildPreview(BuildContext context) => MobileScanner(
    controller: _controller,
    useAppLifecycleState: false,
    fit: BoxFit.cover,
    onDetect: _onDetect,
  );

  void _onDetect(BarcodeCapture capture) {
    for (final Barcode barcode in capture.barcodes) {
      final String? raw = barcode.rawValue;
      if (raw != null && raw.isNotEmpty) {
        _onRead?.call(raw);
        return;
      }
    }
  }

  @override
  Future<void> start(ValueChanged<String> onRead) async {
    if (_disposed) return;
    _onRead = onRead;
    if (_controller.value.isRunning) return;
    await _controller.start();
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    try {
      await _controller.stop();
    } catch (_) {
      // A stopped or closed camera needs no further action.
    }
  }

  @override
  Future<void> setTorch(bool enabled) async {
    if (_disposed || !_controller.value.isInitialized) return;
    if (_torch == enabled) return;
    final TorchState state = _controller.value.torchState;
    if (state == TorchState.unavailable) return;
    _torch = enabled;
    try {
      await _controller.toggleTorch();
    } catch (_) {
      _torch = !enabled;
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _controller.dispose();
    } catch (_) {
      // Nothing else to release.
    }
  }
}
