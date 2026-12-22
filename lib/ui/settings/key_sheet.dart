/// The AddKey / ChangeKey sheet. The key is typed into an obscured field
/// with suggestions and autocorrect off, is checked through [KeyStore],
/// and the text is cleared when the sheet closes. The full key is never
/// shown, logged or kept in the widget tree after saving — only its last
/// four characters come back from the store.
library;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'settings_services.dart';
import 'settings_undo.dart';

/// Opens the key sheet for [providerId]. [hasSaved] picks the 'Change'
/// heading and shows Remove key. On a successful save [onSaved] runs with
/// the provider id so the caller can select it; [onRemoved] runs after the
/// saved key is deleted.
Future<void> showKeySheet(
  BuildContext context, {
  required KeyProviderInfo provider,
  required bool hasSaved,
  required KeyStore store,
  required Future<void> Function(String providerId) onSaved,
  required Future<void> Function() onRemoved,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: '${hasSaved ? 'Change' : 'Add'} ${provider.name} key',
    builder: (BuildContext sheetContext) => _KeySheet(
      provider: provider,
      hasSaved: hasSaved,
      store: store,
      onSaved: onSaved,
      onRemoved: onRemoved,
    ),
  );
}

class _KeySheet extends ConsumerStatefulWidget {
  const _KeySheet({
    required this.provider,
    required this.hasSaved,
    required this.store,
    required this.onSaved,
    required this.onRemoved,
  });

  final KeyProviderInfo provider;
  final bool hasSaved;
  final KeyStore store;
  final Future<void> Function(String providerId) onSaved;
  final Future<void> Function() onRemoved;

  @override
  ConsumerState<_KeySheet> createState() => _KeySheetState();
}

class _KeySheetState extends ConsumerState<_KeySheet> {
  final TextEditingController _key = TextEditingController();
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    // Whatever the field holds — typed or pasted — leaves memory with the
    // sheet.
    _key.clear();
    _key.dispose();
    super.dispose();
  }

  /// The design's checks, in order. Returns an error to show, or null.
  String? _validate(String text) {
    if (text.isEmpty) return 'Paste your key first.';
    if (widget.provider.id != 'claude' && text.startsWith('sk-ant-')) {
      return 'That is a Claude key. Paste your ${widget.provider.name} key '
          'instead.';
    }
    final String? prefix = widget.provider.keyPrefix;
    if (prefix != null && prefix.isNotEmpty && !text.startsWith(prefix)) {
      return '${widget.provider.name} keys start with $prefix. Copy the '
          'whole key and try again.';
    }
    if (text.length < 20) {
      return 'That key looks cut off. Copy the whole key and try again.';
    }
    return null;
  }

  Future<void> _paste() async {
    try {
      final ClipboardData? data = await Clipboard.getData('text/plain');
      final String text = data?.text?.trim() ?? '';
      if (text.isEmpty || !mounted) return;
      setState(() {
        _key.text = text;
        _error = null;
      });
    } catch (_) {
      // No clipboard access: the person can still type or long-press paste.
    }
  }

  Future<void> _save() async {
    if (_checking) return;
    final String text = _key.text.trim();
    final String? problem = _validate(text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final KeySaveResult saved;
    try {
      saved = await widget.store.save(widget.provider.id, text);
    } catch (_) {
      if (mounted) {
        setState(() {
          _checking = false;
          _error = "Couldn't check that key. Try again.";
        });
      }
      return;
    }
    if (!mounted) return;
    switch (saved) {
      case KeyRejected(:final message):
        setState(() {
          _checking = false;
          _error = message;
        });
      case KeySaved():
        // The store took the key; the field does not need to keep it while
        // the service check runs.
        _key.clear();
        bool works;
        try {
          works = await widget.store.test(widget.provider.id);
        } catch (_) {
          works = false;
        }
        if (!mounted) return;
        if (!works) {
          // A key the service refuses is not kept.
          await widget.store.remove(widget.provider.id);
          if (!mounted) return;
          setState(() {
            _checking = false;
            _error =
                "The service didn't accept that key. Check it and "
                'try again.';
          });
          return;
        }
        await widget.onSaved(widget.provider.id);
        if (!mounted) return;
        Navigator.of(context).pop();
        showSettingsToast(
          messenger,
          '${widget.provider.name} key works. Using it now',
        );
    }
  }

  Future<void> _remove() async {
    if (_checking) return;
    setState(() => _checking = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await widget.store.remove(widget.provider.id);
      await widget.onRemoved();
    } catch (_) {
      if (mounted) {
        setState(() => _checking = false);
        showSettingsToast(messenger, "Couldn't remove that key. Try again.");
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    showSettingsToast(messenger, '${widget.provider.name} key removed');
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool empty = _key.text.isEmpty;
    final bool hasError = _error != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${widget.hasSaved ? 'Change' : 'Add'} '
                    '${widget.provider.name} key',
                    style: theme.text.title24.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
            AuroraIconButton(
              icon: Icon(Icons.close, size: 18, color: c.ink),
              semanticLabel: 'Close',
              onPressed: () => Navigator.of(context).pop(),
              backgroundColor: c.soft,
              foregroundColor: c.ink,
              iconSize: 18,
              visualSize: 44,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            style: theme.text.body15.copyWith(color: c.mute),
            children: <InlineSpan>[
              const TextSpan(text: 'Make a key at '),
              TextSpan(
                text: widget.provider.site,
                style: theme.text.body15.copyWith(
                  color: c.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const TextSpan(text: ', copy it, then paste it here.'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // The key field: obscured, no suggestions, no autocorrect.
        Container(
          decoration: BoxDecoration(
            color: c.soft,
            borderRadius: BorderRadius.circular(theme.radii.r20),
            border: Border.all(
              color: hasError ? c.red : Colors.transparent,
              width: 2,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _key,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.visiblePassword,
                  // No autofill hints: the field is excluded from autofill.
                  autofillHints: const <String>[],
                  enableIMEPersonalizedLearning: false,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _save(),
                  style: theme.text.input17.copyWith(color: c.ink),
                  cursorColor: c.actionBlue,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'Your key',
                    hintStyle: theme.text.input17.copyWith(color: c.mute),
                  ),
                ),
              ),
              if (empty)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: TextButton(
                    onPressed: _paste,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      backgroundColor: c.card,
                      foregroundColor: c.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(theme.radii.r16),
                      ),
                    ),
                    child: Text(
                      'Paste',
                      style: theme.text.body15.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (hasError) ...<Widget>[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                _error!,
                style: theme.text.body15.copyWith(color: c.red),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        AuroraPillButton(
          label: _checking ? 'Checking the key…' : 'Save key',
          expanded: true,
          minHeight: 56,
          onPressed: _checking ? null : _save,
        ),
        if (widget.hasSaved) ...<Widget>[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: AuroraPillButton(
              label: 'Remove key',
              kind: AuroraPillButtonKind.danger,
              minHeight: 52,
              onPressed: _checking ? null : _remove,
            ),
          ),
        ],
      ],
    );
  }
}
