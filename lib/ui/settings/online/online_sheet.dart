/// The Aurora online sheet: sign in or make a login, open the email link,
/// choose or type the passphrase, and join an online copy. Closing the
/// sheet drops everything typed; the same-as-password check only knows the
/// password typed in this sheet.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app_providers.dart';
import '../../../online/online_ports.dart';
import '../../shared/shared.dart';
import 'online_text.dart';
import 'words.dart';

/// Where the sheet starts.
enum OnlineStart {
  /// Make a new login, then a new passphrase and the first upload.
  newAccount,

  /// Sign in with an existing login, then type the passphrase.
  existing,

  /// Set a new passphrase for the copy that is already online.
  change,
}

/// Opens the Aurora online sheet.
Future<void> showOnlineSheet(
  BuildContext context, {
  required OnlineAccount account,
  required OnlineStart start,
  String? email,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Aurora online',
    builder: (BuildContext sheetContext) =>
        _OnlineSheet(account: account, start: start, email: email),
  );
}

enum _Step { login, mail, passphrase, join }

enum _Way { newAccount, existing, change }

class _OnlineSheet extends ConsumerStatefulWidget {
  const _OnlineSheet({required this.account, required this.start, this.email});

  final OnlineAccount account;
  final OnlineStart start;
  final String? email;

  @override
  ConsumerState<_OnlineSheet> createState() => _OnlineSheetState();
}

class _OnlineSheetState extends ConsumerState<_OnlineSheet> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _pass = TextEditingController();
  final TextEditingController _repeat = TextEditingController();

  late _Step _step;
  late _Way _way;
  bool _see = false;
  bool _busy = false;
  bool _lost = false;
  bool _sure = false;
  String? _error;
  String? _bad;
  String _tip = '';

  /// The password typed in this sheet, for the same-as-password check.
  /// Never stored anywhere and forgotten with the sheet.
  String? _typedPassword;

  DateTime? _copySynced;

  @override
  void initState() {
    super.initState();
    switch (widget.start) {
      case OnlineStart.newAccount:
        _step = _Step.login;
        _way = _Way.newAccount;
      case OnlineStart.existing:
        _step = _Step.login;
        _way = _Way.existing;
      case OnlineStart.change:
        _step = _Step.passphrase;
        _way = _Way.change;
    }
    _email.text = widget.email ?? '';
    if (_way == _Way.existing) _copySynced = widget.account.copySynced;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _pass.dispose();
    _repeat.dispose();
    super.dispose();
  }

  String get _head => switch (_step) {
    _Step.mail => 'Check your email',
    _Step.join => 'I found your online copy',
    _Step.login => _way == _Way.newAccount ? 'Create your login' : 'Sign in',
    _Step.passphrase =>
      _way == _Way.change
          ? 'Set a new passphrase'
          : _way == _Way.newAccount
          ? 'Choose a passphrase'
          : 'Type your passphrase',
  };

  String _sub(DateTime now) => switch (_step) {
    _Step.mail =>
      'I sent a link to '
          '${_email.text.trim().isEmpty ? 'you@example.com' : _email.text.trim()}'
          '. Open it, then come back here.',
    _Step.join => onlineJoinSub(_copySynced, now),
    _Step.login => 'You use this to sign in from a browser.',
    _Step.passphrase =>
      _way == _Way.existing
          ? 'The one you chose when you first turned this on.'
          : "It locks your data before it's uploaded. Pick something different "
                'from your login password.',
  };

  String get _cta {
    if (_busy) return 'One moment…';
    return switch (_step) {
      _Step.mail => "I've opened it",
      _Step.join => 'Put both together',
      _Step.login => 'Continue',
      _Step.passphrase =>
        _way == _Way.change
            ? 'Save passphrase'
            : _way == _Way.newAccount
            ? 'Lock and upload'
            : 'Turn on',
    };
  }

  bool get _changing => _way == _Way.change;
  bool get _twice => _way != _Way.existing;
  bool get _canForget =>
      _step == _Step.passphrase && _way == _Way.existing && !_lost;

  void _edit(void Function() change) {
    setState(() {
      if (_error != null || _bad != null) {
        _error = null;
        _bad = null;
      }
      change();
    });
  }

  void _fail(String? bad, String message) {
    setState(() {
      _bad = bad;
      _error = message;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _bad = null;
      _tip = '';
    });
    try {
      await action();
    } on OnlineException catch (e) {
      if (mounted) _fail(null, onlineProblemText(e.problem));
    } catch (_) {
      if (mounted) _fail(null, onlineProblemText(OnlineProblem.service));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _goToPassphrase(OnlineFound found) {
    setState(() {
      _pass.clear();
      _repeat.clear();
      _see = false;
      _error = null;
      _bad = null;
      _lost = false;
      // Also after "New here": a copy that is there is never replaced
      // without asking.
      if (found == OnlineFound.copy) {
        _way = _Way.existing;
        _step = _Step.passphrase;
        _copySynced = widget.account.copySynced;
      } else {
        _way = _Way.newAccount;
        _step = _Step.passphrase;
      }
    });
  }

  Future<void> _submit() async {
    switch (_step) {
      case _Step.login:
        final String email = _email.text.trim();
        if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(email)) {
          _fail('mail', 'Type your full email address.');
          return;
        }
        final String password = _password.text;
        if (password.length < kOnlinePasswordMin) {
          _fail(
            'pass',
            _way == _Way.newAccount
                ? 'Use at least 8 characters.'
                : "That email and password don't match.",
          );
          return;
        }
        _typedPassword = password;
        await _run(() async {
          if (_way == _Way.newAccount) {
            await widget.account.createLogin(email, password);
            if (mounted) setState(() => _step = _Step.mail);
          } else {
            final OnlineFound found = await widget.account.signIn(
              email,
              password,
            );
            if (mounted) _password.clear();
            if (mounted) _goToPassphrase(found);
          }
        });
      case _Step.mail:
        await _run(() async {
          final OnlineFound found = await widget.account.signIn();
          if (mounted) _goToPassphrase(found);
        });
      case _Step.passphrase:
        await _submitPassphrase();
      case _Step.join:
        await _join(replace: false);
    }
  }

  Future<void> _submitPassphrase() async {
    final String a = _pass.text;
    final String trimmed = a.trim();
    if (_way == _Way.newAccount &&
        _typedPassword != null &&
        _typedPassword!.isNotEmpty &&
        trimmed == _typedPassword) {
      _fail('a', onlineProblemText(OnlineProblem.samePassword));
      return;
    }
    if (_changing && widget.account.state.stage == OnlineStage.waiting) {
      _fail(null, 'You need internet to set a new passphrase.');
      return;
    }
    if (trimmed.length < kOnlinePassphraseMin) {
      _fail(
        'a',
        _way == _Way.existing
            ? "That passphrase didn't open it. Capitals and spaces count."
            : 'Make it longer. Four or five random words work well.',
      );
      return;
    }
    if (_twice && a != _repeat.text) {
      _fail('b', "These two don't match.");
      return;
    }
    if (_way == _Way.existing) {
      await _run(() async {
        final bool on = await widget.account.unlock(trimmed);
        if (!mounted) return;
        if (on) {
          Navigator.of(context).pop();
        } else {
          setState(() {
            _step = _Step.join;
            _copySynced = widget.account.copySynced;
            _pass.clear();
            _repeat.clear();
            _see = false;
          });
        }
      });
      return;
    }
    if (_changing) {
      await _run(() async {
        await widget.account.changePassphrase(trimmed);
        if (mounted) Navigator.of(context).pop();
      });
      return;
    }
    await _run(() async {
      await widget.account.startNewCopy(trimmed);
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _join({required bool replace}) async {
    await _run(() async {
      await widget.account.join(replace: replace);
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _again() async {
    await _run(() async {
      await widget.account.sendLinkAgain();
      if (mounted) setState(() => _tip = 'Sent again. It can take a minute.');
    });
  }

  void _suggest() {
    final String words = suggestOnlinePassphrase();
    setState(() {
      _error = null;
      _bad = null;
      _pass.text = words;
      _repeat.text = words;
      _see = true;
    });
  }

  void _restart() {
    setState(() {
      _way = _Way.newAccount;
      _lost = false;
      _error = null;
      _bad = null;
      _pass.clear();
      _repeat.clear();
      _see = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final DateTime now = ref.watch(appClockProvider).now();

    final Widget fields = switch (_step) {
      _Step.login => _loginFields(theme, c),
      _Step.passphrase => _passphraseFields(theme, c),
      _Step.join => Text(
        _sure ? onlineJoinReplaceText : onlineJoinTogetherText,
        style: theme.text.body15.copyWith(color: c.mute),
      ),
      _Step.mail => const SizedBox.shrink(),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Semantics(
                    header: true,
                    liveRegion: true,
                    child: Text(
                      _head,
                      style: theme.text.title24.copyWith(color: c.ink),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _sub(now),
                    style: theme.text.body15.copyWith(color: c.mute),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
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
        const SizedBox(height: 16),
        if (_step == _Step.login) ...<Widget>[
          _wayPicker(theme, c),
          const SizedBox(height: 16),
        ],
        fields,
        if (_step == _Step.passphrase && _changing) ...<Widget>[
          const SizedBox(height: 16),
          Text(
            'Your data is locked again and uploaded, so this needs internet. '
            'Every browser is signed out.',
            style: theme.text.body15.copyWith(color: c.mute),
          ),
        ],
        if (_error != null) ...<Widget>[
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: theme.text.body15.copyWith(
                color: c.red,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (_lost) ...<Widget>[
          const SizedBox(height: 16),
          _LostCard(onRestart: _restart),
        ],
        if (_tip.isNotEmpty) ...<Widget>[
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Container(
              decoration: BoxDecoration(
                color: c.blue,
                borderRadius: BorderRadius.circular(theme.radii.r20),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Text(
                _tip,
                style: theme.text.body15.copyWith(color: c.ink),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        AuroraPillButton(
          label: _cta,
          expanded: true,
          minHeight: 56,
          onPressed: _busy ? null : _submit,
        ),
        if (_step == _Step.mail) ...<Widget>[
          const SizedBox(height: 8),
          AuroraPillButton(
            label: 'Send it again',
            kind: AuroraPillButtonKind.soft,
            expanded: true,
            minHeight: 48,
            onPressed: _again,
          ),
        ],
        if (_step == _Step.join) ...<Widget>[
          const SizedBox(height: 8),
          AuroraPillButton(
            label: _sure
                ? "Yes, replace what's here"
                : "Replace what's on this phone",
            kind: AuroraPillButtonKind.danger,
            expanded: true,
            minHeight: 48,
            onPressed: () {
              if (!_sure) {
                setState(() {
                  _sure = true;
                  _error = null;
                  _bad = null;
                });
                return;
              }
              _join(replace: true);
            },
          ),
        ],
        if (_canForget) ...<Widget>[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: AuroraPressable(
              onTap: () => setState(() => _lost = true),
              semanticLabel: 'Forgot your passphrase?',
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    'Forgot your passphrase?',
                    style: theme.text.body15.copyWith(
                      color: c.link,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _wayPicker(AuroraTheme theme, AuroraColors c) {
    Widget pill(String label, _Way way) {
      final bool on = _way == way;
      return Expanded(
        child: AuroraPressable(
          onTap: () => _edit(() {
            _way = way;
            _password.clear();
          }),
          semanticLabel: label,
          toggled: on,
          button: true,
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? c.pill : c.soft,
              borderRadius: BorderRadius.circular(theme.radii.r22),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: theme.text.body15.copyWith(
                fontWeight: FontWeight.w600,
                color: on ? c.onpill : c.ink,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: <Widget>[
        pill('New here', _Way.newAccount),
        const SizedBox(width: 8),
        pill('I have a login', _Way.existing),
      ],
    );
  }

  Widget _loginFields(AuroraTheme theme, AuroraColors c) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _OnlineField(
          label: 'Email',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHint: AutofillHints.email,
          textInputAction: TextInputAction.next,
          hasError: _bad == 'mail',
          onChanged: (_) => _edit(() {}),
        ),
        const SizedBox(height: 16),
        _OnlineField(
          label: 'Password',
          controller: _password,
          obscure: !_see,
          keyboardType: TextInputType.visiblePassword,
          autofillHint: _way == _Way.newAccount
              ? AutofillHints.newPassword
              : AutofillHints.password,
          textInputAction: TextInputAction.done,
          hasError: _bad == 'pass',
          onChanged: (_) => _edit(() {}),
          onSubmitted: (_) => _submit(),
          suffix: _ShowButton(
            showing: _see,
            name: 'password',
            onTap: () => setState(() => _see = !_see),
          ),
        ),
      ],
    );
  }

  Widget _passphraseFields(AuroraTheme theme, AuroraColors c) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _OnlineField(
          label: 'Passphrase',
          controller: _pass,
          obscure: !_see,
          keyboardType: TextInputType.visiblePassword,
          autofillHint: null,
          textInputAction: _twice ? TextInputAction.next : TextInputAction.done,
          hasError: _bad == 'a',
          onChanged: (_) => _edit(() {}),
          onSubmitted: _twice ? null : (_) => _submit(),
          suffix: _ShowButton(
            showing: _see,
            name: 'passphrase',
            onTap: () => setState(() => _see = !_see),
          ),
        ),
        if (_twice) ...<Widget>[
          const SizedBox(height: 16),
          _OnlineField(
            label: 'Type it again',
            controller: _repeat,
            obscure: !_see,
            keyboardType: TextInputType.visiblePassword,
            autofillHint: null,
            textInputAction: TextInputAction.done,
            hasError: _bad == 'b',
            onChanged: (_) => _edit(() {}),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: AuroraPillButton(
              label: 'Suggest one',
              kind: AuroraPillButtonKind.soft,
              minHeight: 44,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              onPressed: _suggest,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: c.peach,
              borderRadius: BorderRadius.circular(theme.radii.r20),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Text.rich(
              TextSpan(
                style: theme.text.body15.copyWith(color: c.ink),
                children: const <InlineSpan>[
                  TextSpan(
                    text: 'Write it down somewhere safe.',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(
                    text:
                        ' Nobody can recover it, including me. If you forget '
                        'it, you can set a new one on this phone.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _OnlineField extends StatelessWidget {
  const _OnlineField({
    required this.label,
    required this.controller,
    required this.keyboardType,
    required this.autofillHint,
    required this.textInputAction,
    required this.hasError,
    required this.onChanged,
    this.obscure = false,
    this.onSubmitted,
    this.suffix,
  });

  final String label;
  final TextEditingController controller;
  final TextInputType keyboardType;
  final String? autofillHint;
  final TextInputAction textInputAction;
  final bool hasError;
  final ValueChanged<String> onChanged;
  final bool obscure;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(label, style: theme.text.body15.copyWith(color: c.mute)),
        ),
        Container(
          decoration: BoxDecoration(
            color: c.soft,
            borderRadius: BorderRadius.circular(theme.radii.r20),
            border: Border.all(
              color: hasError ? c.red : const Color(0x00000000),
              width: 2,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  label: label,
                  textField: true,
                  child: TextField(
                    controller: controller,
                    obscureText: obscure,
                    autocorrect: false,
                    enableSuggestions: false,
                    enableIMEPersonalizedLearning: false,
                    textCapitalization: TextCapitalization.none,
                    keyboardType: keyboardType,
                    textInputAction: textInputAction,
                    autofillHints: autofillHint == null
                        ? const <String>[]
                        : <String>[autofillHint!],
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                    style: theme.text.input17.copyWith(color: c.ink),
                    cursorColor: c.accent,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      hintText: label,
                      hintStyle: theme.text.input17.copyWith(color: c.mute),
                    ),
                  ),
                ),
              ),
              if (suffix != null) ...<Widget>[
                const SizedBox(width: 8),
                suffix!,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ShowButton extends StatelessWidget {
  const _ShowButton({
    required this.showing,
    required this.name,
    required this.onTap,
  });

  final bool showing;
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String label = showing ? 'Hide' : 'Show';
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: '$label $name',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 52),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              label,
              style: theme.text.body15.copyWith(
                fontWeight: FontWeight.w600,
                color: c.link,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LostCard extends StatelessWidget {
  const _LostCard({required this.onRestart});

  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.peach,
        borderRadius: BorderRadius.circular(theme.radii.r20),
      ),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            "Set a new one on the phone you used before. Without that phone, "
            "the online copy can't be opened, and you'd start a new one from "
            'what\'s on this phone.',
            style: theme.text.body15.copyWith(color: c.ink),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: AuroraPressable(
              onTap: onRestart,
              semanticLabel: 'Delete it and start again',
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    'Delete it and start again',
                    style: theme.text.body15.copyWith(
                      color: c.ink,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
