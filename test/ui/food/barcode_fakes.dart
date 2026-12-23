/// Fakes for the barcode tests: no camera, no permission prompt and no
/// network ever runs.
library;

import 'package:aurora/platform/barcode/barcode.dart';
import 'package:material_ui/material_ui.dart';

class FakeBarcodeCamera implements BarcodeCamera {
  FakeBarcodeCamera();

  ValueChanged<String>? _onRead;
  int starts = 0;
  int stops = 0;
  int disposes = 0;
  bool torch = false;
  bool stopped = true;

  @override
  Future<void> start(ValueChanged<String> onRead) async {
    starts++;
    stopped = false;
    _onRead = onRead;
  }

  @override
  Future<void> stop() async {
    stops++;
    stopped = true;
  }

  @override
  Future<void> setTorch(bool enabled) async {
    torch = enabled;
  }

  @override
  Widget buildPreview(BuildContext context) =>
      const SizedBox.expand(key: Key('fake-camera-preview'));

  @override
  Future<void> dispose() async {
    disposes++;
    stops++;
    stopped = true;
  }

  /// A camera read, as the scanner would report it.
  void emit(String raw) => _onRead?.call(raw);
}

class FakeBarcodePermissions implements BarcodePermissions {
  FakeBarcodePermissions(this.current, {CameraAccess? afterRequest})
    : afterRequest = afterRequest ?? current;

  CameraAccess current;
  CameraAccess afterRequest;
  int requests = 0;
  int settings = 0;

  @override
  Future<CameraAccess> status() async => current;

  @override
  Future<CameraAccess> request() async {
    requests++;
    current = afterRequest;
    return current;
  }

  @override
  Future<void> openSettings() async {
    settings++;
  }
}

class FakeBarcodeLookup implements BarcodeLookup {
  FakeBarcodeLookup(this.answer);

  BarcodeLookupResult Function(String code) answer;
  int calls = 0;
  final List<String> codes = <String>[];
  final List<String> versions = <String>[];

  @override
  Future<BarcodeLookupResult> lookup(
    String code, {
    required String appVersion,
  }) async {
    calls++;
    codes.add(code);
    versions.add(appVersion);
    return answer(code);
  }
}
