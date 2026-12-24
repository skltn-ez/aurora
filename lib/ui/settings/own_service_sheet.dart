/// The "Add / Change OpenAI-compatible service" sheet.
///
/// Step 1 (link): address + key, "Test connection" calls [OwnServicesPort.connect].
/// Step 2 (pick): choose models, "Use `name`" checks them then saves.
/// The sheet returns the saved [OwnServiceView], or null when nothing was saved.
/// It never chooses or removes a service in Settings.
library;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../agent/remote/remote_agent.dart';
import '../shared/shared.dart';
import 'own_service_fields.dart';
import 'own_services.dart';

part 'own_service_check.dart';
part 'own_service_picks.dart';

/// Opens the own-service sheet. Returns the saved service, or null.
/// [otherReader] names another saved key that can read photos, if any.
/// [onRemove], when given, is called after the sheet closes when the person
/// confirms removing a saved service.
Future<OwnServiceView?> showOwnServiceSheet(
  BuildContext context, {
  OwnServiceView? existing,
  required bool forVoice,
  String? otherReader,
  Future<void> Function()? onRemove,
}) {
  final OwnServicesPort port = ProviderScope.containerOf(context)
      .read(ownServicesPortProvider);
  final String label = existing == null
      ? 'Add a service'
      : '${existing.name} for ${forVoice ? 'voice' : 'your agent'}';
  return showAuroraBottomSheet<OwnServiceView?>(
    context: context,
    semanticLabel: label,
    builder: (BuildContext _) => _OwnServiceSheet(
      port: port,
      existing: existing,
      forVoice: forVoice,
      otherReader: otherReader,
      onRemove: onRemove,
    ),
  );
}

enum _Step { link, pick, none }

enum _Field { ai, see, hear, say }

class _Pick {
  _Pick({this.value = ''});
  String value;
  String typed = '';
  String search = '';
  String? error;
  final TextEditingController typedCtrl = TextEditingController();
  final TextEditingController searchCtrl = TextEditingController();

  void dispose() {
    typedCtrl.dispose();
    searchCtrl.dispose();
  }

  void reset({required String value}) {
    this.value = value;
    typed = '';
    search = '';
    error = null;
    typedCtrl.clear();
    searchCtrl.clear();
  }
}

class _OwnServiceSheet extends StatefulWidget {
  const _OwnServiceSheet({
    required this.port,
    this.existing,
    required this.forVoice,
    this.otherReader,
    this.onRemove,
  });

  final OwnServicesPort port;
  final OwnServiceView? existing;
  final bool forVoice;
  final String? otherReader;
  final Future<void> Function()? onRemove;

  @override
  State<_OwnServiceSheet> createState() => _OwnServiceSheetState();
}

class _OwnServiceSheetState extends State<_OwnServiceSheet> {
  final TextEditingController _url = TextEditingController();
  final TextEditingController _key = TextEditingController();
  final TextEditingController _sound = TextEditingController(text: 'alloy');

  late _Step _step;
  bool _busy = false;
  bool _trying = false;
  String? _urlError;
  String? _keyError;
  String _name = '';
  List<OwnModel> _found = const <OwnModel>[];

  final _Pick _ai = _Pick();
  final _Pick _see = _Pick(value: 'off');
  final _Pick _hear = _Pick(value: 'phone');
  final _Pick _say = _Pick(value: 'phone');
  AiCancelToken? _cancel;

  bool get _isNew => widget.existing == null;
  bool get _forVoice => widget.forVoice;
  bool get _canDrop =>
      !_isNew && _step != _Step.none && widget.onRemove != null;

  @override
  void initState() {
    super.initState();
    final OwnServiceView? ex = widget.existing;
    if (ex == null) {
      _step = _Step.link;
      return;
    }
    _name = ex.name;
    _found = List<OwnModel>.of(ex.found);
    _url.text = ex.url;
    _ai.value =
        ex.ai ??
        _firstMatch(const <OwnModelKind>[
          OwnModelKind.answers,
          OwnModelKind.answersAndPhotos,
        ], fallback: '');
    _see.value = ex.see ?? 'off';
    // With voice set up before, an empty half means the phone's own.
    final bool voiceSet = ex.hear != null || ex.say != null;
    _hear.value =
        ex.hear ??
        (voiceSet
            ? 'phone'
            : _firstMatch(const <OwnModelKind>[
                OwnModelKind.hears,
              ], fallback: 'phone'));
    _say.value =
        ex.say ??
        (voiceSet
            ? 'phone'
            : _firstMatch(const <OwnModelKind>[
                OwnModelKind.speaks,
              ], fallback: 'phone'));
    _sound.text = ex.sound ?? 'alloy';
    _step = _initialStep();
  }

  /// "Has no voice" only when every model is known to do something else.
  bool get _hasVoice =>
      _found.isEmpty ||
      _found.any(
        (OwnModel m) =>
            m.kind == OwnModelKind.hears ||
            m.kind == OwnModelKind.speaks ||
            m.kind == OwnModelKind.unknown,
      );

  _Step _initialStep() => !_forVoice || _hasVoice ? _Step.pick : _Step.none;

  @override
  void dispose() {
    _cancel?.cancel();
    _url.dispose();
    _key.dispose();
    _sound.dispose();
    _ai.dispose();
    _see.dispose();
    _hear.dispose();
    _say.dispose();
    super.dispose();
  }

  void _close() {
    _cancelCurrent();
    Navigator.of(context).pop();
  }

  Future<void> _remove() async {
    final Future<void> Function()? remove = widget.onRemove;
    if (remove == null) return;
    _cancelCurrent();
    Navigator.of(context).pop();
    await remove();
  }

  String _head() => switch (_step) {
    _Step.link => _isNew ? 'Add a service' : 'Change ${widget.existing!.name}',
    _Step.pick => '${_serviceName()} for ${_forVoice ? 'voice' : 'your agent'}',
    _Step.none => '${_serviceName()} has no voice',
  };

  String _sub() => switch (_step) {
    _Step.link =>
      'Any OpenAI-compatible service works, for your agent, voice or both.',
    _Step.pick =>
      _isNew
          ? 'It answered. I found ${_found.length} models.'
          : 'Pick what each part uses.',
    _Step.none => "It answered, but it has no models that listen or speak. Your phone's own voice still works.",
  };

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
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
                    _head(),
                    style: theme.text.title24.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _sub(),
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            AuroraIconButton(
              icon: Icon(Icons.close, size: 18, color: c.ink),
              semanticLabel: 'Close',
              onPressed: _close,
              backgroundColor: c.soft,
              foregroundColor: c.ink,
              iconSize: 18,
              visualSize: 44,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_step == _Step.link) ..._buildLink(theme, c),
        if (_step == _Step.pick) ..._buildPick(theme, c),
        if (_step == _Step.none) ..._buildNone(theme, c),
      ],
    );
  }

  List<Widget> _buildLink(AuroraTheme theme, AuroraColors c) {
    return <Widget>[
      ownFieldLabel(theme, c, 'Address'),
      const SizedBox(height: 8),
      ownInputBox(
        theme: theme,
        c: c,
        controller: _url,
        hint: 'https://api.example.com/v1',
        semanticLabel: 'Address, also called base URL',
        error: _urlError,
        keyboardType: TextInputType.url,
        showPaste: _noUrl,
        onPaste: () => _pasteInto(_url),
        onChanged: (_) => _onChanged(),
      ),
      if (_urlError != null) ownErrorText(theme, c, _urlError!),
      if (_urlError == null && ownAddressIsOpen(_url.text))
        ownErrorText(
          theme,
          c,
          "This connection isn't locked. Anyone on the same Wi-Fi can read "
          'what you send, on other networks too, and Aurora leaves your key '
          'out. Use https:// if your server has it.',
        ),
      const SizedBox(height: 16),
      ownFieldLabel(theme, c, 'Key'),
      const SizedBox(height: 8),
      ownInputBox(
        theme: theme,
        c: c,
        controller: _key,
        hint: _keyHint,
        semanticLabel: 'Key',
        error: _keyError,
        obscure: true,
        showPaste: _noKey,
        onPaste: () => _pasteInto(_key),
        onChanged: (_) => _onChanged(),
      ),
      if (_keyError != null) ownErrorText(theme, c, _keyError!),
      const SizedBox(height: 16),
      AuroraPillButton(
        label: _busy ? 'Testing it…' : 'Test connection',
        expanded: true,
        minHeight: 56,
        onPressed: _busy ? null : _testConnection,
      ),
      if (_canDrop) ...<Widget>[
        const SizedBox(height: 10),
        _removeButton(theme, c),
      ],
    ];
  }

  List<Widget> _buildNone(AuroraTheme theme, AuroraColors c) {
    return <Widget>[
      AuroraPillButton(
        label: 'Try another service',
        expanded: true,
        minHeight: 56,
        onPressed: () => setState(() {
          _cancelCurrent();
          _step = _Step.link;
          _url.clear();
          _key.clear();
          _urlError = null;
          _keyError = null;
          _busy = false;
          _trying = false;
          _name = '';
          _found = const <OwnModel>[];
        }),
      ),
    ];
  }

  Widget _removeButton(AuroraTheme theme, AuroraColors c) {
    return Center(
      child: TextButton(
        onPressed: _trying || _busy ? null : _remove,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          foregroundColor: c.red,
        ),
        child: Text(
          'Remove this service',
          style: theme.text.body15.copyWith(
            fontWeight: FontWeight.w600,
            color: c.red,
          ),
        ),
      ),
    );
  }
}
