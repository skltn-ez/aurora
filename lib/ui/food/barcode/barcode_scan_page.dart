/// The full-page barcode scan: camera, frame, torch, typing the number, and
/// the lookup. Camera and network sit behind providers, so tests use fakes.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../platform/barcode/barcode.dart';
import '../../shared/shared.dart';
import 'barcode_providers.dart';
import 'barcode_result_sheet.dart';
import 'barcode_simple_sheets.dart';
import 'barcode_type_sheet.dart';

enum _Stage { checking, camera, denied, blocked, looking, typing }

/// Full-page barcode scanner. [onClose] leaves the page.
class BarcodeScanPage extends ConsumerStatefulWidget {
  const BarcodeScanPage({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  ConsumerState<BarcodeScanPage> createState() => _BarcodeScanPageState();
}

class _BarcodeScanPageState extends ConsumerState<BarcodeScanPage>
    with WidgetsBindingObserver {
  _Stage _stage = _Stage.checking;
  CameraAccess _access = CameraAccess.denied;
  bool _asking = false;
  bool _cameraRunning = false;
  bool _handling = false;
  bool _torchOn = false;
  bool? _laptop;

  late final BarcodeCamera _camera;
  late final BarcodePermissions _permissions;

  @override
  void initState() {
    super.initState();
    // Read once: dispose must not touch the provider container.
    _camera = ref.read(barcodeCameraProvider);
    _permissions = ref.read(barcodePermissionsProvider);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_laptop != null) return;
    _laptop = LaptopLayout.of(context);
    if (_laptop == true) {
      _stage = _Stage.typing;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _stage == _Stage.typing && !_handling) {
          unawaited(_askForNumber());
        }
      });
    } else {
      unawaited(_checkPermission());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Stop only: the provider keeps the camera so a later visit can start it.
    unawaited(_camera.stop());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_laptop == true) return;
      if (_stage == _Stage.camera && !_handling) {
        unawaited(_startCamera());
      } else if (_stage == _Stage.denied || _stage == _Stage.blocked) {
        unawaited(_checkPermission());
      }
      return;
    }
    // Backgrounded: release the camera at once.
    if (_cameraRunning) {
      _cameraRunning = false;
      unawaited(_camera.stop());
    }
  }

  Future<void> _checkPermission() async {
    CameraAccess access;
    try {
      access = await _permissions.status();
    } catch (_) {
      access = CameraAccess.denied;
    }
    if (!mounted) return;
    _access = access;
    if (access == CameraAccess.granted) {
      _enterCamera();
    } else {
      setState(
        () => _stage = access == CameraAccess.permanentlyDenied
            ? _Stage.blocked
            : _Stage.denied,
      );
    }
  }

  void _enterCamera() {
    setState(() => _stage = _Stage.camera);
    unawaited(_startCamera());
  }

  Future<void> _startCamera() async {
    if (!mounted || _stage != _Stage.camera || _cameraRunning) return;
    // The preview must be in the tree before mobile_scanner can start.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _stage != _Stage.camera || _cameraRunning) return;
    _cameraRunning = true;
    try {
      await _camera.start(_onRead);
      if (_torchOn) await _camera.setTorch(true);
    } catch (_) {
      _cameraRunning = false;
      if (mounted) setState(() => _stage = _Stage.blocked);
    }
  }

  Future<void> _stopCamera() async {
    if (!_cameraRunning) return;
    _cameraRunning = false;
    await _camera.stop();
  }

  Future<void> _requestPermission() async {
    if (_asking) return;
    setState(() => _asking = true);
    CameraAccess access;
    try {
      access = await _permissions.request();
    } catch (_) {
      access = CameraAccess.denied;
    }
    if (!mounted) return;
    _access = access;
    setState(() {
      _asking = false;
      _stage = access == CameraAccess.granted
          ? _Stage.camera
          : (access == CameraAccess.permanentlyDenied
                ? _Stage.blocked
                : _Stage.denied);
    });
    if (access == CameraAccess.granted) unawaited(_startCamera());
  }

  Future<void> _openSettings() async {
    try {
      await _permissions.openSettings();
    } catch (_) {
      // The page can still type a number.
    }
    if (mounted) await _checkPermission();
  }

  Future<void> _close() async {
    await _stopCamera();
    if (mounted) widget.onClose();
  }

  void _onRead(String raw) {
    if (_handling || _stage != _Stage.camera) return;
    // A wrong check digit is a bad read: keep scanning, never look it up.
    final ValidBarcode? barcode = validateBarcode(raw);
    if (barcode == null) return;
    _handling = true;
    unawaited(_handleCode(barcode.code));
  }

  Future<void> _handleCode(String code) async {
    await _stopCamera();
    if (!mounted) return;
    setState(() => _stage = _Stage.looking);
    final _Outcome outcome = await _resolve(code);
    if (!mounted) return;
    switch (outcome) {
      case _Found(:final FoodProduct product):
        await _showResult(product);
      case _Unknown():
        await _showUnknown(code);
      case _Problem(:final String message):
        await _showProblem(message, code);
    }
  }

  Future<_Outcome> _resolve(String code) async {
    try {
      final FoodProduct? typed = await ref
          .read(knownFoodProductsProvider)
          .find(code);
      if (typed != null) return _Found(typed);
    } catch (_) {
      // A damaged store behaves like an empty one.
    }
    final BarcodeMemory memory = ref.read(barcodeMemoryProvider);
    if (memory.contains(code)) {
      final FoodProduct? product = memory.product(code);
      return product == null ? const _Unknown() : _Found(product);
    }
    final String version = await ref.read(appVersionProvider.future);
    final BarcodeLookupResult result;
    try {
      result = await ref
          .read(barcodeLookupProvider)
          .lookup(code, appVersion: version);
    } catch (_) {
      return const _Problem("Couldn't look that up. Try again.");
    }
    switch (result) {
      case BarcodeFound(:final FoodProduct product):
        memory.rememberProduct(product);
        return _Found(product);
      case BarcodeNotFound():
        memory.rememberNotFound(code);
        return const _Unknown();
      case BarcodeBusy():
        return const _Problem(
          'The food database is busy. Try again in a minute.',
        );
      case BarcodeOffline():
        return const _Problem("You're offline. Try again, or type it in.");
      case BarcodeLookupFailed():
        return const _Problem("Couldn't look that up. Try again.");
    }
  }

  Future<void> _showResult(FoodProduct product) async {
    final bool added = await showBarcodeResultSheet(
      context,
      product: product,
      onAdded: widget.onClose,
    );
    if (!mounted || added) return;
    // Closed without adding: let the user scan another pack.
    _restartScan();
  }

  Future<void> _showUnknown(String code) async {
    final BarcodeNotFoundAction? action = await showBarcodeNotFoundSheet(
      context,
    );
    if (!mounted) return;
    switch (action) {
      case BarcodeNotFoundAction.typeItIn:
        await _typeIn(code);
      case BarcodeNotFoundAction.scanAgain:
      case null:
        _restartScan();
    }
  }

  Future<void> _showProblem(String message, String code) async {
    final BarcodeProblemAction? action = await showBarcodeProblemSheet(
      context,
      message: message,
    );
    if (!mounted) return;
    switch (action) {
      case BarcodeProblemAction.typeItIn:
        await _typeIn(code);
      case BarcodeProblemAction.typeTheNumber:
        await _askForNumber();
      case BarcodeProblemAction.tryAgain:
        await _handleCode(code);
      case null:
        _restartScan();
    }
  }

  Future<void> _typeIn(String code) async {
    final FoodProduct? product = await showBarcodeTypeSheet(
      context,
      code: code,
      save: (FoodProduct product) =>
          ref.read(knownFoodProductsProvider).save(product),
    );
    if (!mounted) return;
    if (product == null) {
      _restartScan();
      return;
    }
    ref.read(barcodeMemoryProvider).rememberProduct(product);
    await _showResult(product);
  }

  Future<void> _askForNumber() async {
    _handling = true;
    await _stopCamera();
    if (!mounted) return;
    final String? code = await showBarcodeNumberSheet(context);
    if (!mounted) return;
    if (code == null) {
      _restartScan();
      return;
    }
    await _handleCode(code);
  }

  void _restartScan() {
    if (!mounted) return;
    _handling = false;
    if (_laptop == true) {
      setState(() => _stage = _Stage.typing);
      return;
    }
    if (_access == CameraAccess.granted) {
      _enterCamera();
    } else {
      setState(
        () => _stage = _access == CameraAccess.permanentlyDenied
            ? _Stage.blocked
            : _Stage.denied,
      );
    }
  }

  Future<void> _toggleTorch() async {
    final bool next = !_torchOn;
    setState(() => _torchOn = next);
    await _camera.setTorch(next);
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool onCamera = _stage == _Stage.camera;
    final Color ink = onCamera ? c.white : c.ink;

    return Scaffold(
      backgroundColor: onCamera ? c.black : c.ground,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ColoredBox(color: onCamera ? c.black : c.ground),
          SafeArea(
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: Row(
                    children: <Widget>[
                      AuroraIconButton(
                        icon: Icon(Icons.arrow_back, size: 20, color: ink),
                        semanticLabel: 'Back',
                        onPressed: () => unawaited(_close()),
                        backgroundColor: onCamera ? Colors.black45 : c.card,
                        foregroundColor: ink,
                        iconSize: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Scan barcode',
                          style: theme.text.title21.copyWith(color: ink),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (onCamera)
                        AuroraIconButton(
                          icon: Icon(
                            _torchOn
                                ? Icons.flashlight_on
                                : Icons.flashlight_off,
                            size: 20,
                            color: ink,
                          ),
                          semanticLabel: _torchOn
                              ? 'Turn the torch off'
                              : 'Turn the torch on',
                          onPressed: () => unawaited(_toggleTorch()),
                          backgroundColor: Colors.black45,
                          foregroundColor: ink,
                          iconSize: 20,
                        ),
                    ],
                  ),
                ),
                Expanded(child: _body(theme)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(AuroraTheme theme) {
    switch (_stage) {
      case _Stage.checking:
        return const Center(child: CircularProgressIndicator());
      case _Stage.looking:
        return _Looking(theme: theme);
      case _Stage.denied:
        return _PermissionBody(
          theme: theme,
          blocked: false,
          asking: _asking,
          onAllow: () => unawaited(_requestPermission()),
          onSettings: null,
          onType: _askForNumber,
        );
      case _Stage.blocked:
        return _PermissionBody(
          theme: theme,
          blocked: true,
          asking: _asking,
          onAllow: null,
          onSettings: () => unawaited(_openSettings()),
          onType: _askForNumber,
        );
      case _Stage.camera:
        return _CameraBody(
          theme: theme,
          preview: _camera.buildPreview,
          onType: _askForNumber,
        );
      case _Stage.typing:
        return _TypingBody(theme: theme, onType: _askForNumber);
    }
  }
}

class _TypingBody extends StatelessWidget {
  const _TypingBody({required this.theme, required this.onType});

  final AuroraTheme theme;
  final VoidCallback onType;

  @override
  Widget build(BuildContext context) {
    final AuroraColors c = theme.colors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Icon(Icons.keyboard_outlined, size: 40, color: c.mute2),
            const SizedBox(height: 14),
            Text(
              'Type the number under the barcode.',
              textAlign: TextAlign.center,
              style: theme.text.body16.copyWith(color: c.ink),
            ),
            const SizedBox(height: 18),
            AuroraPillButton(
              label: 'Type the number',
              expanded: true,
              minHeight: 54,
              onPressed: onType,
            ),
          ],
        ),
      ),
    );
  }
}

class _CameraBody extends StatelessWidget {
  const _CameraBody({
    required this.theme,
    required this.preview,
    required this.onType,
  });

  final AuroraTheme theme;
  final Widget Function(BuildContext) preview;
  final VoidCallback onType;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              preview(context),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const _Frame(),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text(
                        'Point at the barcode',
                        textAlign: TextAlign.center,
                        style: theme.text.body16.copyWith(
                          color: theme.colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: AuroraPillButton(
            label: 'Type the number',
            kind: AuroraPillButtonKind.soft,
            expanded: true,
            minHeight: 54,
            onPressed: onType,
          ),
        ),
      ],
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = (constraints.maxWidth - 64).clamp(140.0, 300.0);
        return Container(
          width: width,
          height: width * 0.58,
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFFFFFFF), width: 3),
            borderRadius: BorderRadius.circular(20),
          ),
        );
      },
    );
  }
}

class _Looking extends StatelessWidget {
  const _Looking({required this.theme});

  final AuroraTheme theme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              'Looking up the barcode…',
              textAlign: TextAlign.center,
              style: theme.text.body16.copyWith(color: theme.colors.mute),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionBody extends StatelessWidget {
  const _PermissionBody({
    required this.theme,
    required this.blocked,
    required this.asking,
    required this.onAllow,
    required this.onSettings,
    required this.onType,
  });

  final AuroraTheme theme;
  final bool blocked;
  final bool asking;
  final VoidCallback? onAllow;
  final VoidCallback? onSettings;
  final VoidCallback onType;

  @override
  Widget build(BuildContext context) {
    final AuroraColors c = theme.colors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Icon(Icons.no_photography_outlined, size: 40, color: c.mute2),
            const SizedBox(height: 14),
            Text(
              'Aurora needs the camera to read a barcode.',
              textAlign: TextAlign.center,
              style: theme.text.body16.copyWith(color: c.ink),
            ),
            const SizedBox(height: 18),
            AuroraPillButton(
              label: blocked
                  ? 'Open settings'
                  : (asking ? 'Asking…' : 'Allow camera'),
              expanded: true,
              minHeight: 54,
              onPressed: asking ? null : (blocked ? onSettings : onAllow),
            ),
            const SizedBox(height: 8),
            AuroraPillButton(
              label: 'Type the number',
              kind: AuroraPillButtonKind.soft,
              expanded: true,
              minHeight: 54,
              onPressed: onType,
            ),
          ],
        ),
      ),
    );
  }
}

sealed class _Outcome {
  const _Outcome();
}

final class _Found extends _Outcome {
  const _Found(this.product);

  final FoodProduct product;
}

final class _Unknown extends _Outcome {
  const _Unknown();
}

final class _Problem extends _Outcome {
  const _Problem(this.message);

  final String message;
}
