/// The gate a computer sees before it is linked: a centred card that asks
/// for the six digit code shown on the phone.
library;

import 'dart:async';

import 'package:aurora/link/link_ports.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/shared/shared.dart';
import 'web_buttons.dart';

/// Formats six digits as "482 913" while they are typed or pasted.
String formatCode(String raw) {
  final String digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  final String cut = digits.length > 6 ? digits.substring(0, 6) : digits;
  return cut.length <= 3 ? cut : '${cut.substring(0, 3)} ${cut.substring(3)}';
}

String codeDigits(String text) => text.replaceAll(RegExp(r'[^0-9]'), '');

class GatePage extends StatefulWidget {
  const GatePage({super.key, required this.link, required this.state});

  final BrowserLink link;
  final BrowserLinkState state;

  @override
  State<GatePage> createState() => _GatePageState();
}

class _GatePageState extends State<GatePage> {
  final TextEditingController _code = TextEditingController();
  final FocusNode _field = FocusNode();
  Timer? _ticker;
  int _remaining = 0;

  @override
  void initState() {
    super.initState();
    _syncCountdown();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _field.requestFocus();
    });
  }

  @override
  void didUpdateWidget(covariant GatePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.stage != widget.state.stage ||
        oldWidget.state.waitSeconds != widget.state.waitSeconds) {
      _syncCountdown();
      if (widget.state.stage == BrowserLinkStage.code) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _field.requestFocus();
        });
      }
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _code.dispose();
    _field.dispose();
    super.dispose();
  }

  void _syncCountdown() {
    _ticker?.cancel();
    _ticker = null;
    final int seconds = widget.state.stage == BrowserLinkStage.wait
        ? widget.state.waitSeconds
        : 0;
    _remaining = seconds < 0 ? 0 : seconds;
    if (widget.state.stage == BrowserLinkStage.wait && _remaining > 0) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          if (_remaining > 0) _remaining--;
        });
        if (_remaining <= 0) {
          timer.cancel();
          _ticker = null;
        }
      });
    }
  }

  bool get _waiting =>
      widget.state.stage == BrowserLinkStage.wait && _remaining > 0;

  bool get _off => widget.state.stage == BrowserLinkStage.off;

  bool get _connecting => widget.state.stage == BrowserLinkStage.connecting;

  bool get _ready {
    if (_off) return true;
    if (_connecting || _waiting) return false;
    return codeDigits(_code.text).length == 6;
  }

  void _submit() {
    if (_connecting || _waiting) return;
    if (_off) {
      unawaited(widget.link.retry());
      return;
    }
    final String digits = codeDigits(_code.text);
    if (digits.length != 6) return;
    unawaited(widget.link.connect(digits));
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String head = _off ? 'See you soon' : 'Hello there';
    final String sub = _off
        ? 'Aurora on the web was turned off on your phone. To carry on, '
              'turn it back on there: Settings, then Use on your computer.'
        : 'Type the code from your phone. It is in Settings, under '
              'Use on your computer.';
    final String cta = _off
        ? 'Try again'
        : (_connecting || _waiting)
        ? 'Connecting…'
        : 'Connect';

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 48 > 0
                      ? constraints.maxHeight - 48
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: AuroraCard(
                      radius: 32,
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 8, 0, 24),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: AuroraFace(
                                kind: AuroraFaceKind.smile,
                                size: 56,
                              ),
                            ),
                          ),
                          Text(
                            head,
                            style: theme.text.script38.copyWith(
                              color: c.ink,
                              fontSize: 40,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            sub,
                            style: theme.text.body16.copyWith(
                              color: c.mute,
                              fontSize: 17,
                            ),
                          ),
                          if (!_off) ...<Widget>[
                            const SizedBox(height: 20),
                            _CodeField(
                              controller: _code,
                              focusNode: _field,
                              enabled: !_connecting && !_waiting,
                              onChanged: (_) => setState(() {}),
                              onSubmitted: (_) => _submit(),
                            ),
                          ],
                          if (widget.state.stage == BrowserLinkStage.wrongCode)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  "That code didn't work. Codes change every "
                                  '5 minutes, so check your phone for the new one.',
                                  style: theme.text.body15.copyWith(
                                    color: c.red,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          if (_waiting)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  'Too many wrong codes. Try again in '
                                  '$_remaining seconds.',
                                  style: theme.text.body15.copyWith(
                                    color: c.red,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 16),
                          WebPillButton(
                            label: cta,
                            onPressed: _ready ? _submit : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CodeField extends StatelessWidget {
  const _CodeField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Semantics(
      label: 'Code from your phone',
      textField: true,
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: c.soft,
          borderRadius: BorderRadius.circular(22),
        ),
        alignment: Alignment.center,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          enabled: enabled,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          inputFormatters: <TextInputFormatter>[
            TextInputFormatter.withFunction((
              TextEditingValue oldValue,
              TextEditingValue newValue,
            ) {
              final String formatted = formatCode(newValue.text);
              return TextEditingValue(
                text: formatted,
                selection: TextSelection.collapsed(offset: formatted.length),
              );
            }),
          ],
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          style: theme.text.input21Semi.copyWith(
            fontSize: 36,
            fontWeight: FontWeight.w600,
            letterSpacing: 3,
            color: c.ink,
          ),
          cursorColor: c.accent,
          decoration: InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            hintText: '000 000',
            hintStyle: theme.text.input21Semi.copyWith(
              fontSize: 36,
              fontWeight: FontWeight.w600,
              letterSpacing: 3,
              color: c.mid,
            ),
          ),
        ),
      ),
    );
  }
}
