/// The Talk screen: the conversation with Aurora, hint chips, typing or
/// speaking, answer cards with Edit and Undo, and read-aloud.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app_providers.dart';
import '../../assistant/assistant.dart';
import '../../data/data.dart';
import '../../platform/voice/voice.dart';
import '../shared/shared.dart';
import '../today/today_toast.dart';
import 'talk_composer.dart';
import 'talk_fix.dart';
import 'talk_list.dart';

/// Talk page. [onBack] leaves the page; the camera, keys and memory buttons
/// hand off to the shell; [onEdit] opens the thing a card points at.
class TalkPage extends ConsumerStatefulWidget {
  const TalkPage({
    super.key,
    required this.onBack,
    this.onOpenCamera,
    this.onOpenKeys,
    this.onOpenMemory,
    this.onEdit,
    this.startListening = false,
  });

  final VoidCallback onBack;
  final VoidCallback? onOpenCamera;
  final VoidCallback? onOpenKeys;
  final VoidCallback? onOpenMemory;
  final void Function(CardEntry card)? onEdit;

  /// Opens with the microphone already listening.
  final bool startListening;

  @override
  ConsumerState<TalkPage> createState() => _TalkPageState();
}

class _TalkPageState extends ConsumerState<TalkPage>
    with WidgetsBindingObserver {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _draft = TextEditingController();
  final FocusNode _focus = FocusNode();

  // Read once in initState: ref must not be used in dispose.
  late final Assistant _assistant;
  late final Voice _voice;

  StreamSubscription<List<ChatEntry>>? _chatSub;
  StreamSubscription<bool>? _thinkingSub;
  StreamSubscription<List<String>>? _hintsSub;

  List<ChatEntry> _entries = const <ChatEntry>[];
  List<String> _hints = const <String>[];
  bool _thinking = false;
  bool _loaded = false;
  bool _atBottom = true;
  bool _readAloud = false;

  /// Cards the user just undid here, faded before the stream catches up.
  final Set<String> _faded = <String>{};

  /// Ids already in the conversation when it first arrived. Read-aloud only
  /// ever speaks answers that land while the page is open.
  final Set<String> _seen = <String>{};

  // Voice.
  StreamSubscription<VoiceEvent>? _voiceSub;
  bool _listening = false;
  bool _voiceFinished = false;
  String _partial = '';
  double _level = 0;

  // Fixing a heard message.
  String? _fixingId;
  String _keptDraft = '';
  String _fixingOriginalText = '';

  @override
  void initState() {
    super.initState();
    _assistant = ref.read(assistantProvider);
    _voice = ref.read(voiceProvider);
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _chatSub = _assistant.watchChat().listen(
      _onChat,
      onError: (_) => _toast("Couldn't load the conversation"),
    );
    _thinkingSub = _assistant.watchThinking().listen((bool thinking) {
      if (!mounted) return;
      setState(() => _thinking = thinking);
      _maybeScroll();
    });
    _hintsSub = _assistant.watchHints().listen((List<String> hints) {
      if (mounted) setState(() => _hints = hints);
    });
    if (widget.startListening) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startListening();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_chatSub?.cancel());
    unawaited(_thinkingSub?.cancel());
    unawaited(_hintsSub?.cancel());
    unawaited(_voiceSub?.cancel());
    unawaited(_voice.stopSpeaking());
    _scroll.dispose();
    _draft.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Backgrounding stops the microphone and any answer being read aloud.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _cancelVoice();
      unawaited(_voice.stopSpeaking());
    }
  }

  // ---------------------------------------------------------------
  // Fixing
  // ---------------------------------------------------------------

  bool get _fixing => _fixingId != null;

  void _startFix(UserEntry entry) {
    if (_thinking) return;
    if (_fixingId == entry.id) {
      // Already fixing this one: just refocus the field.
      _focusFieldEnd();
      return;
    }
    setState(() {
      if (_fixingId == null) {
        _keptDraft = _draft.text;
      }
      _fixingId = entry.id;
      _fixingOriginalText = entry.text;
      _draft.text = entry.text;
      _draft.selection = TextSelection.collapsed(offset: entry.text.length);
    });
    _endVoice();
    _focusFieldEnd();
  }

  void _cancelFix() {
    if (!_fixing) return;
    // Words still being heard were meant for the fix: do not send them.
    if (_listening) _endVoice();
    setState(_endFixingRestoreDraftLocked);
  }

  void _endFixingRestoreDraftLocked() {
    _draft.text = _keptDraft;
    _draft.selection = TextSelection.collapsed(offset: _keptDraft.length);
    _fixingId = null;
    _keptDraft = '';
    _fixingOriginalText = '';
  }

  void _focusFieldEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      _draft.selection = TextSelection.collapsed(offset: _draft.text.length);
    });
  }

  void _syncFixingLocked() {
    final String? id = _fixingId;
    if (id == null) return;
    UserEntry? found;
    for (final ChatEntry e in _entries) {
      if (e is UserEntry && e.id == id) {
        found = e;
        break;
      }
    }
    if (found == null || !found.canFix) {
      _endFixingRestoreDraftLocked();
    }
  }

  // ---------------------------------------------------------------
  // Chat
  // ---------------------------------------------------------------

  void _onChat(List<ChatEntry> entries) {
    if (!mounted) return;
    if (!_loaded) {
      _seen.addAll(entries.map((ChatEntry e) => e.id));
    } else {
      for (final ChatEntry entry in entries) {
        if (_seen.add(entry.id)) _maybeSpeak(entry);
      }
    }
    _loaded = true;
    setState(() {
      _entries = List<ChatEntry>.of(entries);
      _syncFixingLocked();
    });
    _maybeScroll();
  }

  void _maybeSpeak(ChatEntry entry) {
    if (!_readAloud || _listening) return;
    final String? text = switch (entry) {
      TextEntry text => text.text,
      CardEntry card => <String>[
        card.label,
        card.title,
        card.detail,
      ].where((String s) => s.isNotEmpty).join('. '),
      UserEntry() => null,
    };
    if (text == null || text.trim().isEmpty) return;
    unawaited(_voice.speak(text));
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final ScrollPosition position = _scroll.position;
    _atBottom = position.pixels >= position.maxScrollExtent - 24;
  }

  /// Follows new messages only while the user is already at the bottom.
  void _maybeScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || !_atBottom) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _send(String raw, {bool heard = false}) {
    final String text = raw.trim();
    if (text.isEmpty) return;
    final String? replaces = _fixingId;
    final String original = _fixingOriginalText;
    if (replaces != null) {
      // Same words as before: fixing just ends, nothing is sent, no toast.
      if (text == original.trim()) {
        setState(_endFixingRestoreDraftLocked);
        return;
      }
      setState(_endFixingRestoreDraftLocked);
      unawaited(_sendFix(text, replaces));
      return;
    }
    _draft.clear();
    unawaited(_assistant.send(text, heard: heard));
    if (mounted) setState(() {});
  }

  Future<void> _sendFix(String text, String replaces) async {
    final SendOutcome outcome;
    try {
      outcome = await _assistant.send(text, heard: true, replaces: replaces);
    } catch (_) {
      if (mounted) _toast("Couldn't send that. Try again.");
      return;
    }
    if (!mounted) return;
    if (outcome == SendOutcome.kept) {
      _toast(kTalkFixKeptToast);
    }
    // stopped: nothing. answered: the stream updates the chat.
  }

  // ---------------------------------------------------------------
  // Voice
  // ---------------------------------------------------------------

  void _startListening() {
    if (_listening) return;
    _voiceFinished = false;
    unawaited(_voice.stopSpeaking());
    setState(() {
      _listening = true;
      _partial = '';
      _level = 0;
    });
    _voiceSub = _voice.listen().listen(
      _onVoiceEvent,
      onDone: _voiceStreamDone,
      onError: (Object _) => _voiceProblem(
        const VoiceProblem(
          VoiceProblemKind.failed,
          "Couldn't hear you. Try again.",
        ),
      ),
    );
  }

  void _onVoiceEvent(VoiceEvent event) {
    if (!mounted) return;
    switch (event) {
      case VoiceLevel():
        setState(() => _level = event.level.clamp(0.0, 1.0));
      case PartialWords():
        setState(() => _partial = event.text);
      case Heard():
        _heard(event.text);
      case VoiceProblem():
        _voiceProblem(event);
    }
  }

  void _heard(String text) {
    _endVoice();
    // Empty means nothing was said: back to normal, nothing sent.
    if (text.trim().isNotEmpty) _send(text, heard: true);
  }

  void _voiceProblem(VoiceProblem problem) {
    _endVoice();
    if (!mounted) return;
    if (problem.kind == VoiceProblemKind.permanentlyDenied) {
      _toast(
        problem.message,
        actionLabel: 'Open settings',
        onAction: () async {
          try {
            await openAppSettings();
          } catch (_) {
            // No settings screen in tests or on odd devices.
          }
        },
      );
    } else {
      _toast(problem.message);
    }
  }

  void _voiceStreamDone() {
    if (!mounted || !_listening) return;
    _endVoice();
  }

  /// The stop button: finish with what was heard so far.
  void _finishListening() {
    if (!_listening || _voiceFinished) return;
    _voiceFinished = true;
    unawaited(_voice.finish());
  }

  /// Stops listening for good: leaving the page or backgrounding.
  void _cancelVoice() {
    _endVoice();
  }

  /// Drops the voice subscription and returns the bar to normal.
  void _endVoice() {
    unawaited(_voiceSub?.cancel());
    _voiceSub = null;
    _voiceFinished = true;
    if (!mounted) return;
    setState(() {
      _listening = false;
      _partial = '';
      _level = 0;
    });
  }

  // ---------------------------------------------------------------
  // Cards
  // ---------------------------------------------------------------

  void _confirm(CardEntry card) => unawaited(_assistant.confirm(card.id));
  void _reject(CardEntry card) => unawaited(_assistant.reject(card.id));

  Future<void> _undoCard(CardEntry card) async {
    final UndoAnswer answer;
    try {
      answer = await _assistant.undo(card.id);
    } catch (_) {
      _toast("Couldn't undo that. Try again.");
      return;
    }
    if (!mounted) return;
    switch (answer) {
      case UndoAnswer.done:
        setState(() => _faded.add(card.id));
      case UndoAnswer.changedSince:
        _toast('Something newer changed it, so it was left alone');
      case UndoAnswer.gone:
        _toast('That was already taken back');
    }
  }

  VoidCallback? _actionFor(TextAction? action) {
    if (action == null) return null;
    return switch (action) {
      TextAction.openCamera => widget.onOpenCamera,
      TextAction.openKeys => widget.onOpenKeys,
      TextAction.openMemory => widget.onOpenMemory,
    };
  }

  void _toast(String message, {String? actionLabel, VoidCallback? onAction}) {
    if (!mounted) return;
    // A newer message replaces the one on screen instead of queueing behind it.
    ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
    showTodayToast(
      context,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      bottomPadding: 150,
    );
  }

  // ---------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Map<String, Setting> all =
        ref.watch(settingsProvider).value ?? const <String, Setting>{};
    _readAloud = SettingsRepository.boolOf(all, SettingKeys.readAloud);
    final AuroraFaceKind face = AuroraFaceKind.fromId(
      SettingsRepository.stringOf(all, SettingKeys.assistantFace),
    );

    return Scaffold(
      backgroundColor: c.ground,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
              child: Row(
                children: <Widget>[
                  AuroraIconButton(
                    icon: Icon(Icons.chevron_left, size: 24, color: c.ink),
                    semanticLabel: 'Back',
                    onPressed: widget.onBack,
                    backgroundColor: c.card,
                    foregroundColor: c.ink,
                  ),
                  const SizedBox(width: 12),
                  AuroraFace(
                    kind: face,
                    size: 40,
                    mood: _listening
                        ? AuroraFaceMood.hearing
                        : _thinking
                        ? AuroraFaceMood.thinking
                        : AuroraFaceMood.idle,
                  ),
                  const SizedBox(width: 12),
                  // Expanded so a large text size ellipsises instead of
                  // overflowing the 360 px row.
                  Expanded(
                    child: AuroraScriptTitle(
                      'Aurora',
                      style: theme.text.script34,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: TalkChatList(
                controller: _scroll,
                entries: _entries,
                thinking: _thinking,
                faded: _faded,
                actionFor: _actionFor,
                onEdit: widget.onEdit,
                onUndo: (CardEntry card) => unawaited(_undoCard(card)),
                onConfirm: _confirm,
                onReject: _reject,
                fixingId: _fixingId,
                onFix: _startFix,
              ),
            ),
            TalkComposer(
              hints: _hints,
              listening: _listening,
              partial: _partial,
              level: _level,
              draft: _draft,
              focusNode: _focus,
              onDraftChanged: () => setState(() {}),
              onSend: _send,
              onCamera: widget.onOpenCamera,
              onSpeak: _startListening,
              onStop: _finishListening,
              fixHintText: _fixing
                  ? talkFixHint(draftEmpty: _draft.text.trim().isEmpty)
                  : null,
              onCancelFix: _fixing ? _cancelFix : null,
            ),
          ],
        ),
      ),
    );
  }
}
