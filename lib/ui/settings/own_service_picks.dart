// ignore_for_file: invalid_use_of_protected_member
part of 'own_service_sheet.dart';

extension _OwnServiceSheetPicks on _OwnServiceSheetState {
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
    if (_canDrop) {
      out.add(const SizedBox(height: 2));
      out.add(_removeButton(theme, c));
    }
    return out;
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
