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

/// Opens the own-service sheet. Returns the saved service, or null.
/// [otherReader] names another saved key that can read photos, if any.
Future<OwnServiceView?> showOwnServiceSheet(
  BuildContext context, {
  OwnServiceView? existing,
  required bool forVoice,
  String? otherReader,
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
  });

  final OwnServicesPort port;
  final OwnServiceView? existing;
  final bool forVoice;
  final String? otherReader;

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

  void _cancelCurrent() {
    _cancel?.cancel();
    _cancel = null;
  }

  void _onChanged() {
    _cancelCurrent();
    setState(() {
      _busy = false;
      _trying = false;
      _urlError = null;
      _keyError = null;
      _ai.error = null;
      _see.error = null;
      _hear.error = null;
      _say.error = null;
    });
  }

  String get _keyHint {
    final OwnServiceView? ex = widget.existing;
    if (ex == null) return 'Leave empty if none';
    if (ex.keyLast4 != null) return 'Saved, ends in ${ex.keyLast4}';
    if (ex.hasKey) return 'Saved';
    return 'No key saved';
  }

  bool get _noUrl => _url.text.isEmpty;
  bool get _noKey => _key.text.isEmpty;
  String _host() => Uri.tryParse(_url.text.trim())?.host ?? '';
  String _serviceName() {
    if (_name.isNotEmpty) return _name;
    final String h = _host();
    return h.isNotEmpty ? h : 'This service';
  }

  _Pick _pickFor(_Field f) => switch (f) {
    _Field.ai => _ai,
    _Field.see => _see,
    _Field.hear => _hear,
    _Field.say => _say,
  };

  String _real(_Pick p) => p.value == 'typed' ? p.typed.trim() : p.value;

  String? _realOrNull(_Pick p) {
    final String v = _real(p);
    if (v.isEmpty || v == 'off' || v == 'phone') return null;
    return v;
  }

  /// The model for photos: the answers model itself when it can see.
  String? get _photoModel => _aiSees ? _real(_ai) : _realOrNull(_see);

  bool get _isReady {
    if (_forVoice) {
      final String h = _real(_hear);
      final String s = _real(_say);
      return h.isNotEmpty && s.isNotEmpty && !(h == 'phone' && s == 'phone');
    }
    return _real(_ai).isNotEmpty && (_aiSees || _real(_see).isNotEmpty);
  }

  List<String> _candidates(_Field field) {
    final bool Function(OwnModelKind) matches = switch (field) {
      _Field.ai => (
        OwnModelKind k,
      ) => k == OwnModelKind.answers || k == OwnModelKind.answersAndPhotos,
      _Field.see => (OwnModelKind k) => k == OwnModelKind.answersAndPhotos,
      _Field.hear => (OwnModelKind k) => k == OwnModelKind.hears,
      _Field.say => (OwnModelKind k) => k == OwnModelKind.speaks,
    };
    final List<String> known = <String>[];
    final List<String> unknown = <String>[];
    final Set<String> seen = <String>{};
    for (final OwnModel m in _found) {
      if (!seen.add(m.id)) continue;
      if (matches(m.kind)) {
        known.add(m.id);
      } else if (m.kind == OwnModelKind.unknown) {
        unknown.add(m.id);
      }
    }
    return <String>[...known, ...unknown];
  }

  String _firstMatch(List<OwnModelKind> kinds, {required String fallback}) {
    for (final OwnModel m in _found) {
      if (kinds.contains(m.kind)) return m.id;
    }
    // One of unknown kind is a fair first guess for answers only.
    if (kinds.contains(OwnModelKind.answers)) {
      for (final OwnModel m in _found) {
        if (m.kind == OwnModelKind.unknown) return m.id;
      }
    }
    return fallback;
  }

  bool get _aiSees {
    final String ai = _real(_ai);
    if (ai.isEmpty) return false;
    for (final OwnModel m in _found) {
      if (m.id == ai && m.kind == OwnModelKind.answersAndPhotos) return true;
    }
    return false;
  }

  bool get _noSeeModels =>
      !_found.any((OwnModel m) => m.kind == OwnModelKind.answersAndPhotos);

  void _applyError(
    OwnTestStatus status, {
    String? host,
    String? name,
    _Field? field,
    String? model,
  }) {
    final String msg = ownStatusMessage(
      status,
      host: host,
      name: name,
      model: model,
    );
    if (field != null) {
      _pickFor(field).error = msg;
      return;
    }
    switch (status) {
      case OwnTestStatus.badAddress:
      case OwnTestStatus.notHttps:
      case OwnTestStatus.offline:
      case OwnTestStatus.failed:
      case OwnTestStatus.limitReached:
      case OwnTestStatus.notSupported:
        _urlError = msg;
      case OwnTestStatus.needsKey:
      case OwnTestStatus.badKey:
        _keyError = msg;
      case OwnTestStatus.noSuchModel:
        _urlError = msg;
      case OwnTestStatus.works:
        break;
    }
  }

  Future<void> _pasteInto(TextEditingController c) async {
    try {
      final ClipboardData? data = await Clipboard.getData('text/plain');
      final String text = data?.text?.trim() ?? '';
      if (text.isEmpty || !mounted) return;
      c.text = text;
      _onChanged();
    } catch (_) {
      // No clipboard access: the person can still type or long-press paste.
    }
  }

  Future<void> _testConnection() async {
    if (_busy) return;
    final String rawUrl = _url.text.trim();
    if (rawUrl.isEmpty) {
      setState(
        () => _urlError =
            'Paste the address first. Your service calls it the base URL.',
      );
      return;
    }
    final String noSlash = rawUrl.replaceAll(RegExp(r'/+$'), '');
    final Uri? uri = Uri.tryParse(noSlash);
    final String host = uri?.host ?? '';
    final bool hasScheme =
        rawUrl.startsWith('https://') || rawUrl.startsWith('http://');
    if (!hasScheme || host.isEmpty) {
      setState(() => _urlError = 'Start the address with https://');
      return;
    }
    if (uri != null && uri.userInfo.isNotEmpty) {
      setState(
        () =>
            _urlError = 'Take out the part before the @ and put the key below.',
      );
      return;
    }
    if (rawUrl.toLowerCase().startsWith('http://') && !ownIsHomeHost(host)) {
      setState(
        () => _urlError = "Use https:// so nobody can read your key on the way. Plain http is only for a server on your home network.",
      );
      return;
    }
    final OwnServiceView? ex = widget.existing;
    final String typedKey = _key.text.trim();
    if (ex != null && ex.hasKey && typedKey.isEmpty) {
      final String oldHost = ownHostOf(ex.url);
      if (oldHost.isNotEmpty && oldHost.toLowerCase() != host.toLowerCase()) {
        setState(
          () => _keyError =
              'This is a different address, so it needs its own key.',
        );
        return;
      }
    }

    _cancelCurrent();
    final AiCancelToken cancel = AiCancelToken();
    _cancel = cancel;
    setState(() {
      _busy = true;
      _urlError = null;
      _keyError = null;
      _ai.error = null;
      _see.error = null;
      _hear.error = null;
      _say.error = null;
    });

    final OwnConnectResult res = await widget.port.connect(
      url: noSlash,
      key: typedKey.isEmpty ? null : typedKey,
      existingId: ex?.id,
      cancel: cancel,
    );
    if (!mounted || cancel.isCancelled || _cancel != cancel) return;
    _cancel = null;
    if (!res.ok) {
      setState(() {
        _busy = false;
        _applyError(res.status, host: host, name: _name.isEmpty ? host : _name);
      });
      return;
    }

    final String name = res.name ?? (host.isEmpty ? 'This service' : host);
    setState(() {
      _busy = false;
      _name = name;
      _found = List<OwnModel>.of(res.models);
      _url.text = res.url ?? noSlash;
      if (_forVoice) {
        _hear.reset(
          value: _firstMatch(const <OwnModelKind>[
            OwnModelKind.hears,
          ], fallback: 'phone'),
        );
        _say.reset(
          value: _firstMatch(const <OwnModelKind>[
            OwnModelKind.speaks,
          ], fallback: 'phone'),
        );
        _sound.text = 'alloy';
        _step = _hasVoice ? _Step.pick : _Step.none;
      } else {
        _ai.reset(
          value: _firstMatch(const <OwnModelKind>[
            OwnModelKind.answers,
            OwnModelKind.answersAndPhotos,
          ], fallback: ''),
        );
        _see.reset(
          value: _firstMatch(const <OwnModelKind>[
            OwnModelKind.answersAndPhotos,
          ], fallback: 'off'),
        );
        _step = _Step.pick;
      }
    });
  }

  Future<void> _useService() async {
    if (_trying || !_isReady) return;
    final String url = _url.text.trim().replaceAll(RegExp(r'/+$'), '');
    final String typedKey = _key.text.trim();
    final OwnServiceView? ex = widget.existing;
    final String name = _serviceName();

    _cancelCurrent();
    final AiCancelToken cancel = AiCancelToken();
    _cancel = cancel;
    setState(() {
      _trying = true;
      _ai.error = null;
      _see.error = null;
      _hear.error = null;
      _say.error = null;
    });

    final bool ok = await _checkModels(
      url: url,
      key: typedKey.isEmpty ? null : typedKey,
      existingId: ex?.id,
      name: name,
      cancel: cancel,
    );
    if (!mounted || cancel.isCancelled || _cancel != cancel) return;
    if (!ok) {
      _cancel = null;
      setState(() => _trying = false);
      return;
    }

    final OwnSaveResult saved = await widget.port.save(
      id: ex?.id,
      url: url,
      key: typedKey.isEmpty ? null : typedKey,
      name: name,
      found: _found,
      updateAi: !_forVoice,
      ai: !_forVoice ? _real(_ai) : null,
      see: !_forVoice ? _photoModel : null,
      updateVoice: _forVoice,
      hear: _forVoice ? _realOrNull(_hear) : null,
      say: _forVoice ? _realOrNull(_say) : null,
      sound: _forVoice
          ? (_realOrNull(_say) == null
                ? null
                : (_sound.text.trim().isEmpty ? 'alloy' : _sound.text.trim()))
          : null,
    );
    if (!mounted || cancel.isCancelled || _cancel != cancel) return;
    _cancel = null;
    switch (saved) {
      case OwnSaveSuccess(:final OwnServiceView service):
        Navigator.of(context).pop(service);
      case OwnSaveFailure(:final OwnTestStatus status):
        setState(() {
          _trying = false;
          if (status == OwnTestStatus.badKey ||
              status == OwnTestStatus.needsKey) {
            _keyError = ownStatusMessage(status, host: _host(), name: name);
            _step = _Step.link;
          } else if (status == OwnTestStatus.badAddress ||
              status == OwnTestStatus.notHttps) {
            _urlError = ownStatusMessage(status, host: _host(), name: name);
            _step = _Step.link;
          } else {
            final _Field f = _forVoice ? _Field.say : _Field.ai;
            _pickFor(f).error = ownStatusMessage(
              status,
              host: _host(),
              name: name,
            );
          }
        });
    }
  }

  Future<bool> _checkModels({
    required String url,
    required String? key,
    required String? existingId,
    required String name,
    required AiCancelToken cancel,
  }) async {
    if (_forVoice) {
      return _checkVoice(
        url: url,
        key: key,
        existingId: existingId,
        name: name,
        cancel: cancel,
      );
    }
    final String ai = _real(_ai);
    final OwnTestStatus a = await widget.port.checkAnswers(
      url: url,
      key: key,
      existingId: existingId,
      model: ai,
      cancel: cancel,
    );
    if (cancel.isCancelled || !mounted) return false;
    if (a != OwnTestStatus.works) {
      setState(
        () => _applyError(
          a,
          host: _host(),
          name: name,
          field: _Field.ai,
          model: ai,
        ),
      );
      return false;
    }
    final String? see = _photoModel;
    if (see != null) {
      final OwnTestStatus p = await widget.port.checkPhotos(
        url: url,
        key: key,
        existingId: existingId,
        model: see,
        cancel: cancel,
      );
      if (cancel.isCancelled || !mounted) return false;
      if (p != OwnTestStatus.works) {
        setState(
          () => _applyError(
            p,
            host: _host(),
            name: name,
            field: _aiSees ? _Field.ai : _Field.see,
            model: see,
          ),
        );
        return false;
      }
    }
    return true;
  }

  Future<bool> _checkVoice({
    required String url,
    required String? key,
    required String? existingId,
    required String name,
    required AiCancelToken cancel,
  }) async {
    final String? hear = _realOrNull(_hear);
    final String? say = _realOrNull(_say);
    final String sound = _sound.text.trim().isEmpty
        ? 'alloy'
        : _sound.text.trim();
    OwnSpeakCheckResult? speak;
    if (say != null) {
      speak = await widget.port.checkSpeaks(
        url: url,
        key: key,
        existingId: existingId,
        model: say,
        sound: sound,
        cancel: cancel,
      );
      if (cancel.isCancelled || !mounted) return false;
      if (!speak.ok) {
        setState(
          () => _applyError(
            speak!.status,
            host: _host(),
            name: name,
            field: _Field.say,
            model: say,
          ),
        );
        return false;
      }
    }
    if (hear != null) {
      final OwnTestStatus h = await widget.port.checkHears(
        url: url,
        key: key,
        existingId: existingId,
        model: hear,
        audio: speak?.audio,
        fileExtension: speak?.fileExtension ?? 'wav',
        cancel: cancel,
      );
      if (cancel.isCancelled || !mounted) return false;
      if (h != OwnTestStatus.works) {
        setState(
          () => _applyError(
            h,
            host: _host(),
            name: name,
            field: _Field.hear,
            model: hear,
          ),
        );
        return false;
      }
    }
    return true;
  }

  void _close() {
    _cancelCurrent();
    Navigator.of(context).pop();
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
    ];
  }

  List<Widget> _buildPick(AuroraTheme theme, AuroraColors c) {
    final List<Widget> out = <Widget>[];
    if (!_forVoice) {
      out.addAll(
        _buildPickField(
          theme,
          c,
          field: _Field.ai,
          label: 'Model for answers',
          hint: 'Model name',
        ),
      );
      if (!_aiSees) {
        out.add(const SizedBox(height: 16));
        final String? other = widget.otherReader;
        final String found = _noSeeModels
            ? "I didn't find a model here that reads photos, so "
            : '';
        final String photos = _noSeeModels ? 'photo' : 'Photo';
        final String note = _see.value != 'off'
            ? ''
            : other != null
            ? '$found${photos}s go to $other, with the key you saved.'
            : '$found$photos reading is off. Pick or type one, or add another key.';
        out.addAll(
          _buildPickField(
            theme,
            c,
            field: _Field.see,
            label: 'Model for food and receipt photos',
            hint: 'Model name',
            last: <(String, String)>[
              ('off', other == null ? 'Off' : 'Use $other'),
            ],
            note: note,
          ),
        );
      }
    } else {
      out.addAll(
        _buildPickField(
          theme,
          c,
          field: _Field.hear,
          label: 'Model that hears you',
          hint: 'Model name',
          last: const <(String, String)>[('phone', "Phone's own")],
        ),
      );
      out.add(const SizedBox(height: 16));
      out.addAll(
        _buildPickField(
          theme,
          c,
          field: _Field.say,
          label: 'Model that speaks',
          hint: 'Model name',
          last: const <(String, String)>[('phone', "Phone's own")],
        ),
      );
      if (_real(_say) != 'phone') {
        out.add(const SizedBox(height: 16));
        out.add(ownFieldLabel(theme, c, 'Voice name'));
        out.add(const SizedBox(height: 8));
        out.add(
          ownPlainInput(
            theme,
            c,
            controller: _sound,
            hint: 'Voice name',
            semanticLabel: 'Voice name',
            onChanged: (_) => _onChanged(),
          ),
        );
        out.add(const SizedBox(height: 8));
        out.add(
          Text(
            'Your service lists the names you can use.',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
        );
      }
    }
    out.add(const SizedBox(height: 16));
    out.add(
      Text(
        "I'll send each model one tiny test. A paid service may charge a tiny amount for it.",
        style: theme.text.body15.copyWith(color: c.mute),
      ),
    );
    out.add(const SizedBox(height: 16));
    out.add(
      Opacity(
        opacity: _isReady ? 1.0 : 0.4,
        child: AuroraPillButton(
          label: _trying ? 'Testing it…' : 'Use ${_serviceName()}',
          expanded: true,
          minHeight: 56,
          onPressed: _trying ? null : _useService,
        ),
      ),
    );
    if (!_isNew && _step == _Step.pick) {
      out.add(const SizedBox(height: 10));
      out.add(
        Center(
          child: TextButton(
            onPressed: _trying
                ? null
                : () => setState(() {
                    _cancelCurrent();
                    _step = _Step.link;
                    _busy = false;
                    _trying = false;
                  }),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
              foregroundColor: c.ink,
            ),
            child: Text(
              'Change address or key',
              style: theme.text.body15.copyWith(
                fontWeight: FontWeight.w600,
                color: c.ink,
              ),
            ),
          ),
        ),
      );
    }
    return out;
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

  List<Widget> _buildPickField(
    AuroraTheme theme,
    AuroraColors c, {
    required _Field field,
    required String label,
    required String hint,
    List<(String, String)> last = const <(String, String)>[],
    String note = '',
  }) {
    final _Pick p = _pickFor(field);
    return ownPickField(
      theme,
      c,
      fieldName: field.name,
      label: label,
      hint: hint,
      candidates: _candidates(field),
      value: p.value,
      typedCtrl: p.typedCtrl,
      searchCtrl: p.searchCtrl,
      error: p.error,
      last: last,
      note: note,
      onPick: (String id) {
        _cancelCurrent();
        setState(() {
          p.value = id;
          p.error = null;
          _trying = false;
        });
      },
      onSearch: (String v) {
        _cancelCurrent();
        setState(() {
          p.search = v;
          _trying = false;
        });
      },
      onTyped: (String v) {
        _cancelCurrent();
        setState(() {
          p.typed = v;
          p.error = null;
          _trying = false;
        });
      },
    );
  }
}
