/// The three-step Welcome flow: Aurora's greeting, the user's name, and the
/// daily calorie goal. It writes settings through [SettingsRepository] and
/// asks for no permission itself.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import '../money/money_undo.dart';
import '../shared/shared.dart';
import 'welcome_keys.dart';

/// First-run flow. Calls [onDone] after saving; the shell navigates away.
class WelcomeFlow extends ConsumerStatefulWidget {
  const WelcomeFlow({super.key, required this.onDone});

  /// Runs once the name and goals are saved. The flow does not navigate.
  final Future<void> Function() onDone;

  @override
  ConsumerState<WelcomeFlow> createState() => _WelcomeFlowState();
}

class _WelcomeFlowState extends ConsumerState<WelcomeFlow> {
  static const List<String> _cta = <String>[
    'Get started',
    'Continue',
    'Start my day',
  ];

  static const int _kcalStep = 50;
  static const int _kcalMin = 1000;

  int _step = 0;
  int _kcal = 2100;
  bool _saving = false;
  bool _loaded = false;
  bool _advancing = false;
  final TextEditingController _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Prefill name and goal from settings so a rerun does not lose them.
  Future<void> _loadSettings() async {
    try {
      final Map<String, Setting> all = await ref
          .read(settingsRepositoryProvider)
          .all();
      if (!mounted) return;
      setState(() {
        _name.text =
            SettingsRepository.stringOf(all, WelcomeKeys.userName) ?? '';
        _kcal = SettingsRepository.intOf(
          all,
          SettingKeys.kcalGoal,
          fallback: 2100,
        );
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  void _next() {
    if (_advancing || _saving) return;
    if (_step < 2) {
      // Lock until the next frame so a double tap cannot skip a step.
      _advancing = true;
      setState(() => _step++);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _advancing = false;
      });
      return;
    }
    _finish();
  }

  Future<void> _finish() async {
    if (_saving) return;
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    setState(() => _saving = true);
    try {
      final SettingsRepository settings = ref.read(settingsRepositoryProvider);
      final String name = _name.text.trim();
      if (name.isNotEmpty) {
        await settings.setString(WelcomeKeys.userName, name);
      }
      await settings.setInt(SettingKeys.kcalGoal, _kcal);
      await widget.onDone();
    } catch (_) {
      if (messenger != null) {
        showMoneyToast(messenger, "Couldn't save. Try again.");
      }
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // System back walks the steps instead of leaving: the typed name and
    // picked goal live in this state, so going back keeps them.
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop && _step > 0) setState(() => _step--);
      },
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 34),
          child: Column(
            children: <Widget>[
              Expanded(
                child: AuroraPageSwitcher(
                  index: _step,
                  itemBuilder: (BuildContext context, int index) =>
                      _stepBody(context, index),
                ),
              ),
              const SizedBox(height: 16),
              AuroraPillButton(
                label: _saving ? 'Saving…' : _cta[_step],
                expanded: true,
                onPressed: _saving ? null : _next,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stepBody(BuildContext context, int step) {
    return switch (step) {
      0 => _stepZero(context),
      1 => _stepName(context),
      _ => _stepGoal(context),
    };
  }

  /// Centers [children] when they fit and scrolls them when large text makes
  /// them taller than the step area.
  Widget _stepScroll({
    required CrossAxisAlignment crossAxisAlignment,
    required List<Widget> children,
  }) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: crossAxisAlignment,
              children: children,
            ),
          ),
        );
      },
    );
  }

  // Step 0: the greeting with Aurora's two example replies.
  Widget _stepZero(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final TextStyle bubble = auroraSans(
      fontSize: 19,
      height: 1.6,
      color: c.onpill,
    );
    return _stepScroll(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 300),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            decoration: BoxDecoration(
              color: c.pill,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(26),
                topRight: Radius.circular(26),
                bottomLeft: Radius.circular(26),
                bottomRight: Radius.circular(6),
              ),
            ),
            child: Text.rich(
              TextSpan(
                style: bubble,
                children: <InlineSpan>[
                  const TextSpan(text: 'Remind me to '),
                  _chip(c, c.blue, 'pay rent', bubble, bold: true),
                  const TextSpan(text: ' '),
                  _chip(c, c.peach, 'on Friday at 9', bubble),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: 240,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(6),
              topRight: Radius.circular(26),
              bottomLeft: Radius.circular(26),
              bottomRight: Radius.circular(26),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _chipBox(c, c.blue, 'Pay rent', bubble, bold: true),
              const SizedBox(height: 10),
              _chipBox(
                c,
                c.peach,
                'Friday, 9:00 am',
                auroraSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  height: 1.6,
                  color: c.ink,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        AuroraScriptTitle("Hi, I'm Aurora", style: theme.text.script50),
        const SizedBox(height: 12),
        Text(
          'Just tell me things. I keep your tasks, habits and spending, '
          'count calories from a photo, and point out what to change.',
          textAlign: TextAlign.center,
          style: auroraSans(fontSize: 18, height: 1.35, color: c.mid),
        ),
        const SizedBox(height: 28),
      ],
    );
  }

  // Step 1: the name field.
  Widget _stepName(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return _stepScroll(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AuroraScriptTitle(
          'What should I call you?',
          style: theme.text.script44,
        ),
        const SizedBox(height: 20),
        AuroraTextField(
          controller: _name,
          hintText: 'Your name',
          semanticLabel: 'Your name',
          autofocus: true,
          enabled: _loaded,
          style: theme.text.input24Semi,
          backgroundColor: c.card,
          borderRadius: theme.radii.r28,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          minHeight: 72,
        ),
      ],
    );
  }

  // Step 2: the daily calorie goal.
  Widget _stepGoal(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return _stepScroll(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AuroraScriptTitle('Your daily calories', style: theme.text.script44),
        const SizedBox(height: 10),
        Text(
          'Pick a goal. You can change it in Settings.',
          style: auroraSans(fontSize: 18, height: 1.35, color: c.mid),
        ),
        const SizedBox(height: 20),
        AuroraCard(
          radius: theme.radii.r32,
          padding: const EdgeInsets.all(10),
          child: Center(
            child: AuroraStepper(
              value: '${_grouped(_kcal)} kcal',
              semanticLabel: 'daily calories',
              decreaseLabel: 'Less, daily calories',
              increaseLabel: 'More, daily calories',
              onDecrease: _kcal > _kcalMin
                  ? () => setState(() => _kcal -= _kcalStep)
                  : null,
              onIncrease: () => setState(() => _kcal += _kcalStep),
            ),
          ),
        ),
      ],
    );
  }

  /// An inline rounded chip inside a chat bubble, like the design's
  /// highlighted words.
  WidgetSpan _chip(
    AuroraColors c,
    Color bg,
    String text,
    TextStyle base, {
    bool bold = false,
  }) {
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          style: base.copyWith(
            fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
            color: c.ink,
          ),
        ),
      ),
    );
  }

  /// The same chip as a standalone widget, for the Aurora reply bubble.
  Widget _chipBox(
    AuroraColors c,
    Color bg,
    String text,
    TextStyle base, {
    bool bold = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: base.copyWith(
          fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
          color: c.ink,
        ),
      ),
    );
  }

  String _grouped(int n) => n.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (Match m) => ',',
  );
}
