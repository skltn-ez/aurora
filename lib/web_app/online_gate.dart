/// The pages a browser shows while Aurora online is locked: sign in, the
/// passphrase, loading, and the pages an email link can open.
library;

import 'dart:async';

import 'package:aurora/online/online_ports.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/shared/shared.dart';
import 'web_buttons.dart';

/// The sentence shown for each way a gate action can fail.
String onlineProblemText(OnlineProblem problem) => switch (problem) {
  OnlineProblem.offline =>
    "There's no internet. Check your connection and try again.",
  OnlineProblem.service =>
    "The online service didn't answer. Try again in a moment.",
  OnlineProblem.wrongLogin => "That email and password don't match.",
  OnlineProblem.notConfirmed => 'Open the link in the email first.',
  OnlineProblem.closed =>
    'New logins are switched off for this copy of Aurora.',
  OnlineProblem.tooManyTries =>
    'Too many tries. Wait a few minutes, then try again.',
  OnlineProblem.wrongPassphrase =>
    "That passphrase didn't open it. Capitals and spaces count.",
  OnlineProblem.samePassword =>
    'This is your login password. Pick something else, because the password '
        'is sent when you sign in and the passphrase never is.',
  OnlineProblem.signedOut =>
    'This browser was signed out from your phone. Sign in again to carry on.',
  OnlineProblem.newerApp => 'Your phone has a newer Aurora. Reload this page.',
  OnlineProblem.clock =>
    "This computer's date or time is wrong. Set it right first.",
};

bool _validEmail(String value) =>
    RegExp(r'^\S+@\S+\.\S+$').hasMatch(value.trim());

/// The card a person sees before the app opens.
class OnlineGatePage extends StatefulWidget {
  const OnlineGatePage({super.key, required this.browser, required this.state});

  final OnlineBrowser? browser;
  final OnlineBrowserState state;

  @override
  State<OnlineGatePage> createState() => _OnlineGatePageState();
}

class _OnlineGatePageState extends State<OnlineGatePage> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _passphrase = TextEditingController();
  final TextEditingController _newPassword = TextEditingController();
  final FocusNode _emailFocus = FocusNode(debugLabel: 'online email');
  final FocusNode _passwordFocus = FocusNode(debugLabel: 'online password');
  final FocusNode _passphraseFocus = FocusNode(debugLabel: 'online passphrase');
  final FocusNode _newPasswordFocus = FocusNode(
    debugLabel: 'online new password',
  );
  final FocusNode _buttonFocus = FocusNode(debugLabel: 'online cta');

  bool _showPassword = false;
  bool _showPassphrase = false;
  bool _keep = false;
  bool _busy = false;
  String? _error;
  bool _calm = false;
  String? _tip;

  OnlineGate get _gate => widget.state.gate;

  @override
  void initState() {
    super.initState();
    _focusFirstEmpty();
  }

  @override
  void didUpdateWidget(covariant OnlineGatePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.gate != widget.state.gate ||
        oldWidget.browser != widget.browser) {
      _error = null;
      _calm = false;
      _tip = null;
      _busy = false;
      _showPassword = false;
      _showPassphrase = false;
      _focusFirstEmpty();
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passphrase.dispose();
    _newPassword.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _passphraseFocus.dispose();
    _newPasswordFocus.dispose();
    _buttonFocus.dispose();
    super.dispose();
  }

  void _focusFirstEmpty() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      switch (_gate) {
        case OnlineGate.signIn:
          if (_email.text.trim().isEmpty) {
            _emailFocus.requestFocus();
          } else if (_password.text.isEmpty) {
            _passwordFocus.requestFocus();
          } else {
            _emailFocus.requestFocus();
          }
        case OnlineGate.passphrase:
          _passphraseFocus.requestFocus();
        case OnlineGate.newPassword:
          _newPasswordFocus.requestFocus();
        default:
          break;
      }
    });
  }

  void _fail(String message, {bool calm = false}) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _calm = calm;
      _tip = null;
      _busy = false;
    });
    _focusFirstEmpty();
  }

  void _sayTip(String message) {
    if (!mounted) return;
    setState(() {
      _tip = message;
      _error = null;
      _calm = false;
      _busy = false;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _tip = null;
      _calm = false;
    });
    try {
      await action();
    } on OnlineException catch (e) {
      _fail(onlineProblemText(e.problem));
    } catch (_) {
      _fail(onlineProblemText(OnlineProblem.service));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    if (_busy || widget.browser == null) return;
    switch (_gate) {
      case OnlineGate.signIn:
        _signIn();
      case OnlineGate.passphrase:
        _unlock();
      case OnlineGate.newPassword:
        _savePassword();
      case OnlineGate.signedOut:
      case OnlineGate.linkTooOld:
        widget.browser!.toSignIn();
      case OnlineGate.emailConfirmed:
      case OnlineGate.loading:
      case OnlineGate.open:
      case OnlineGate.opening:
        break;
    }
  }

  void _signIn() {
    final String email = _email.text.trim();
    final String password = _password.text;
    if (!_validEmail(email) || password.length < kOnlinePasswordMin) {
      _fail(onlineProblemText(OnlineProblem.wrongLogin));
      return;
    }
    unawaited(
      _run(() async {
        await widget.browser!.signIn(email, password);
        if (mounted) _password.clear();
      }),
    );
  }

  void _unlock() {
    final String key = _passphrase.text.trim();
    if (key.length < kOnlinePassphraseMin) {
      _fail(onlineProblemText(OnlineProblem.wrongPassphrase));
      return;
    }
    final bool stay = _keep;
    unawaited(
      _run(() async {
        await widget.browser!.unlock(key, stay: stay);
      }),
    );
  }

  void _savePassword() {
    final String password = _newPassword.text;
    if (password.length < kOnlinePasswordMin) {
      _fail('Use at least 8 characters.');
      return;
    }
    unawaited(
      _run(() async {
        await widget.browser!.setPassword(password);
      }),
    );
  }

  void _forgot() {
    if (_gate == OnlineGate.passphrase) {
      _sayTip(
        'You can set a new one on your phone: Settings, Aurora online, '
        'Passphrase.',
      );
      return;
    }
    final String email = _email.text.trim();
    if (!_validEmail(email) || widget.browser == null) {
      _fail('Type your email first, then tap this again.');
      return;
    }
    unawaited(
      _run(() async {
        await widget.browser!.forgotPassword(email);
        if (mounted) {
          _sayTip(
            'If that email has a login, a link to set a new password is on '
            'its way.',
          );
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String? error =
        _error ??
        (widget.state.noInternet
            ? onlineProblemText(OnlineProblem.offline)
            : null);

    final ({
      String head,
      String sub,
      String cta,
      String? help,
      bool email,
      bool password,
      bool passphrase,
      bool newPassword,
      bool loading,
      bool keep,
    })
    copy = switch (_gate) {
      OnlineGate.signIn => (
        head: 'Welcome back',
        sub: 'Sign in with the login you made on your phone.',
        cta: 'Sign in',
        help: 'Forgot your password?',
        email: true,
        password: true,
        passphrase: false,
        newPassword: false,
        loading: false,
        keep: false,
      ),
      OnlineGate.passphrase => (
        head: 'Unlock your data',
        sub:
            "Type the passphrase you chose on your phone. It's checked in "
            'this browser and never sent.',
        cta: 'Unlock',
        help: 'Forgot your passphrase?',
        email: false,
        password: false,
        passphrase: true,
        newPassword: false,
        loading: false,
        keep: true,
      ),
      OnlineGate.loading => (
        head: 'Getting your things',
        sub: 'The first time takes a moment.',
        cta: '',
        help: null,
        email: false,
        password: false,
        passphrase: false,
        newPassword: false,
        loading: true,
        keep: false,
      ),
      OnlineGate.signedOut => (
        head: 'See you soon',
        sub:
            'This browser was signed out from your phone, and its saved data '
            'is cleared. Your phone still has everything.',
        cta: 'Sign in again',
        help: null,
        email: false,
        password: false,
        passphrase: false,
        newPassword: false,
        loading: false,
        keep: false,
      ),
      OnlineGate.newPassword => (
        head: 'Choose a new password',
        sub:
            "This is for signing in. Don't use your passphrase here. That "
            'one stays the same.',
        cta: 'Save password',
        help: null,
        email: false,
        password: false,
        passphrase: false,
        newPassword: true,
        loading: false,
        keep: false,
      ),
      OnlineGate.emailConfirmed => (
        head: 'Email confirmed',
        sub:
            'Go back to Aurora on your phone to choose your passphrase. You '
            'can close this page.',
        cta: '',
        help: null,
        email: false,
        password: false,
        passphrase: false,
        newPassword: false,
        loading: false,
        keep: false,
      ),
      OnlineGate.linkTooOld => (
        head: 'This link is too old',
        sub:
            'Links work once, for one hour. Type your email on the sign-in '
            'page to get a new one.',
        cta: 'Go to sign in',
        help: null,
        email: false,
        password: false,
        passphrase: false,
        newPassword: false,
        loading: false,
        keep: false,
      ),
      OnlineGate.opening || OnlineGate.open => (
        head: '',
        sub: '',
        cta: '',
        help: null,
        email: false,
        password: false,
        passphrase: false,
        newPassword: false,
        loading: false,
        keep: false,
      ),
    };

    final bool showButton = copy.cta.isNotEmpty;
    final bool buttonEnabled =
        !_busy &&
        widget.browser != null &&
        error != onlineProblemText(OnlineProblem.tooManyTries);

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
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: AutofillGroup(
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
                              copy.head,
                              style: theme.text.script38.copyWith(
                                color: c.ink,
                                fontSize: 40,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              copy.sub,
                              style: theme.text.body16.copyWith(
                                color: c.mute,
                                fontSize: 17,
                              ),
                            ),
                            if (copy.email) ...<Widget>[
                              const SizedBox(height: 14),
                              _GateField(
                                label: 'Email',
                                controller: _email,
                                focusNode: _emailFocus,
                                autofill: AutofillHints.email,
                                obscure: false,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => _clearError(),
                                onSubmitted: (_) => _submit(),
                                error: error != null && !_calm,
                              ),
                            ],
                            if (copy.password) ...<Widget>[
                              const SizedBox(height: 14),
                              _GateField(
                                label: 'Password',
                                controller: _password,
                                focusNode: _passwordFocus,
                                autofill: AutofillHints.password,
                                obscure: !_showPassword,
                                textInputAction: TextInputAction.done,
                                onChanged: (_) => _clearError(),
                                onSubmitted: (_) => _submit(),
                                error: error != null && !_calm,
                                trailing: _ShowHideButton(
                                  show: _showPassword,
                                  onTap: () => setState(
                                    () => _showPassword = !_showPassword,
                                  ),
                                ),
                              ),
                            ],
                            if (copy.newPassword) ...<Widget>[
                              const SizedBox(height: 14),
                              _GateField(
                                label: 'New password',
                                controller: _newPassword,
                                focusNode: _newPasswordFocus,
                                autofill: AutofillHints.newPassword,
                                obscure: !_showPassword,
                                textInputAction: TextInputAction.done,
                                onChanged: (_) => _clearError(),
                                onSubmitted: (_) => _submit(),
                                error: error != null && !_calm,
                                trailing: _ShowHideButton(
                                  show: _showPassword,
                                  onTap: () => setState(
                                    () => _showPassword = !_showPassword,
                                  ),
                                ),
                              ),
                            ],
                            if (copy.passphrase) ...<Widget>[
                              const SizedBox(height: 14),
                              _GateField(
                                label: 'Passphrase',
                                controller: _passphrase,
                                focusNode: _passphraseFocus,
                                autofill: null,
                                obscure: !_showPassphrase,
                                textInputAction: TextInputAction.done,
                                onChanged: (_) => _clearError(),
                                onSubmitted: (_) => _submit(),
                                error: error != null && !_calm,
                                trailing: _ShowHideButton(
                                  show: _showPassphrase,
                                  onTap: () => setState(
                                    () => _showPassphrase = !_showPassphrase,
                                  ),
                                ),
                              ),
                            ],
                            if (copy.keep) ...<Widget>[
                              const SizedBox(height: 12),
                              _StayUnlocked(
                                value: _keep,
                                onChanged: (bool value) =>
                                    setState(() => _keep = value),
                              ),
                            ],
                            if (copy.loading) ...<Widget>[
                              const SizedBox(height: 20),
                              _Progress(progress: widget.state.progress),
                            ],
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    error,
                                    style: theme.text.body15.copyWith(
                                      color: c.red,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            if (_tip != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Semantics(
                                  liveRegion: true,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: c.blue,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 12,
                                      ),
                                      child: Text(
                                        _tip!,
                                        style: theme.text.body15.copyWith(
                                          color: c.ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (showButton) ...<Widget>[
                              const SizedBox(height: 18),
                              Focus(
                                focusNode: _buttonFocus,
                                child: WebPillButton(
                                  label: _busy ? 'One moment…' : copy.cta,
                                  onPressed: buttonEnabled ? _submit : null,
                                  minHeight: 56,
                                  fontSize: 17,
                                ),
                              ),
                            ],
                            if (copy.help != null) ...<Widget>[
                              const SizedBox(height: 4),
                              Center(
                                child: TextButton(
                                  onPressed: _busy ? null : _forgot,
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(44, 44),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    foregroundColor: c.link,
                                  ),
                                  child: Text(
                                    copy.help!,
                                    style: theme.text.body15Semi.copyWith(
                                      color: c.link,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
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

  void _clearError() {
    if (_error == null && _tip == null) return;
    setState(() {
      _error = null;
      _calm = false;
      _tip = null;
    });
  }
}

class _GateField extends StatelessWidget {
  const _GateField({
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.autofill,
    required this.obscure,
    required this.onChanged,
    required this.onSubmitted,
    required this.error,
    this.keyboardType,
    this.textInputAction,
    this.trailing,
  });

  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String? autofill;
  final bool obscure;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final bool error;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Text(label, style: theme.text.body15.copyWith(color: c.mute)),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
          decoration: BoxDecoration(
            color: c.soft,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: error ? c.red : const Color(0x00000000),
              width: 2,
            ),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  label: label,
                  textField: true,
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    obscureText: obscure,
                    keyboardType: keyboardType,
                    textInputAction: textInputAction,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: autofill == null
                        ? null
                        : <String>[autofill!],
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                    style: theme.text.input17.copyWith(color: c.ink),
                    cursorColor: c.accent,
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ],
    );
  }
}

class _ShowHideButton extends StatelessWidget {
  const _ShowHideButton({required this.show, required this.onTap});

  final bool show;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Semantics(
      button: true,
      label: show ? 'Hide' : 'Show',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16)),
          child: Text(
            show ? 'Hide' : 'Show',
            style: theme.text.body15Semi.copyWith(color: c.link),
          ),
        ),
      ),
    );
  }
}

class _StayUnlocked extends StatelessWidget {
  const _StayUnlocked({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return MergeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: value,
                  onChanged: (bool? next) => onChanged(next ?? false),
                  activeColor: c.accent,
                  side: BorderSide(color: c.mute3, width: 2),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Stay unlocked here',
                      style: theme.text.body15Semi.copyWith(color: c.ink),
                    ),
                    Text(
                      'Only on your own computer',
                      style: theme.text.body15.copyWith(color: c.mute),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final double value = progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0;
    final int pct = (value * 100).round();
    return Semantics(
      label: 'Opening your data',
      value: '$pct%',
      child: ExcludeSemantics(
        child: Container(
          height: 10,
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: c.track,
            borderRadius: BorderRadius.circular(5),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: value,
                child: Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: c.accent,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
