// ignore_for_file: invalid_use_of_protected_member
part of 'own_service_sheet.dart';

extension _OwnServiceSheetCheck on _OwnServiceSheetState {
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
}
