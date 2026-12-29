/// The Talk screen: the conversation with Aurora, hint chips, typing or
/// speaking, answer cards with Edit and Undo, and read-aloud.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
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
import 'talk_select.dart';
import 'talk_speech.dart';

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
    this.showBack = true,
    this.voice = true,
    this.panel = false,
    this.focusNode,
  });

  final VoidCallback onBack;
  final VoidCallback? onOpenCamera;
  final VoidCallback? onOpenKeys;
  final VoidCallback? onOpenMemory;
  final void Function(CardEntry card)? onEdit;

  /// False in the browser panel, which has no page to go back to.
  final bool showBack;

  /// False in the browser panel: no microphone and no reading aloud.
  final bool voice;

  /// True inside the laptop layout: a fixed panel with the "Talk" heading,
  /// Send always shown and Enter sending.
  final bool panel;

  /// Lets the shell put the cursor in the box from elsewhere on the page.
  final FocusNode? focusNode;

  @override
  ConsumerState<TalkPage> createState() => _TalkPageState();
}

class _TalkPageState extends ConsumerState<TalkPage>
    with WidgetsBindingObserver {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _draft = TextEditingController();
  FocusNode? _ownedFocus;
  final ScrollController _draftScroll = ScrollController();
  final GlobalKey _topBarKey = GlobalKey();
  final GlobalKey _bottomBarKey = GlobalKey();

  // Measured heights of the floating bars inside the page's Stack. The chat
  // list pads by these so its first and last messages clear the bars.
  double _topBarHeight = 0;
  double _bottomBarHeight = 0;
  bool _measureScheduled = false;
  double _keyboard = 0;

  // Read once in initState: ref must not be used in dispose.
  late final Assistant _assistant;
  late final Voice _voice;
  late final RingerModeReader _ringer;

  bool _keyRegistered = false;

  StreamSubscription<List<ChatEntry>>? _chatSub;
  StreamSubscription<bool>? _thinkingSub;
  StreamSubscription<List<String>>? _hintsSub;

  List<ChatEntry> _entries = const <ChatEntry>[];
  List<String> _hints = const <String>[];
  bool _thinking = false;
  bool _loaded = false;
  bool _atBottom = true;
  bool _sendAfterSpeaking = false;
  bool _screenReader = false;
  bool _appPaused = false;
  bool _left = false;

  /// Answers waiting to be read, oldest first, and the one being read now.
  final List<String> _speechQueue = <String>[];
  bool _reading = false;

  /// Changes whenever reading stops, so a late voice call cannot restart it.
  int _speechEpoch = 0;

  /// Cards the user just undid here, faded before the stream catches up.
  final Set<String> _faded = <String>{};

  /// Ids already in the conversation when it first arrived. Read-aloud only
  /// ever speaks answers that land while the page is open.
  final Set<String> _seen = <String>{};

  // Voice and the box.
  StreamSubscription<VoiceEvent>? _voiceSub;
  bool _listening = false;
  bool _voiceFinished = false;
  double _level = 0;

  /// Changes on every listen and every stop, so a late event from an older
  /// listen can never touch the box.
  int _voiceEpoch = 0;

  /// Text in the box when listening started, and how it joined with speech.
  String _voiceBase = '';
  bool _voiceReplaces = false;
  bool _voiceApplied = false;
  bool _voiceBaseHeard = false;
  bool _voiceBaseSpoke = false;

  /// The box holds words that were heard, so Send passes heard.
  bool _heardInBox = false;

  /// A listen ended with words in the box, so the check line shows.
  bool _spoke = false;

  /// The last listen heard nothing, so the missed line shows.
  bool _missed = false;

  /// The messages picked for deleting, or null when none are being picked.
  Set<String>? _selected;

  // Fixing a heard message.
  String? _fixingId;
  String _keptDraft = '';
  bool _keptHeard = false;
  bool _keptSpoke = false;
  bool _keptMissed = false;
  String _fixingOriginalText = '';

  FocusNode get _focus {
    final FocusNode? external = widget.focusNode;
    if (external != null) return external;
    return _ownedFocus ??= FocusNode();
  }

  @override
  void initState() {
    super.initState();
    _assistant = ref.read(assistantProvider);
    _voice = ref.read(voiceProvider);
    _ringer = ref.read(ringerModeProvider);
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
    // Opening Talk starts in the box with the keyboard up. It never starts
    // the microphone by itself. The browser panel is focused only when the
    // person opens Talk.
    if (!widget.panel) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
    if (widget.panel) {
      HardwareKeyboard.instance.addHandler(_onHardwareKey);
      _keyRegistered = true;
    }
  }

  /// In the browser panel Enter sends and Shift+Enter makes a new line.
  bool _onHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey == LogicalKeyboardKey.escape && _selected != null) {
      _stopSelecting();
      return true;
    }
    if (event.logicalKey != LogicalKeyboardKey.enter &&
        event.logicalKey != LogicalKeyboardKey.numpadEnter) {
      return false;
    }
    if (!_focus.hasFocus) return false;
    if (HardwareKeyboard.instance.isShiftPressed) {
      _insertNewline();
      return true;
    }
    final String text = _draft.text.trim();
    if (text.isEmpty) return false;
    _send(text, heard: false);
    return true;
  }

  void _insertNewline() {
    final TextSelection selection = _draft.selection;
    final int start = selection.isValid ? selection.start : _draft.text.length;
    final int end = selection.isValid ? selection.end : _draft.text.length;
    final String text = _draft.text.replaceRange(start, end, '\n');
    _draft.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + 1),
    );
    _onDraftChanged();
  }

  @override
  void dispose() {
    if (_keyRegistered) HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    WidgetsBinding.instance.removeObserver(this);
    _voiceEpoch++;
    // No rebuild from here on: the page is going away.
    _reading = false;
    _cancelSpeech();
    unawaited(_chatSub?.cancel());
    unawaited(_thinkingSub?.cancel());
    unawaited(_hintsSub?.cancel());
    unawaited(_voiceSub?.cancel());
    unawaited(_voice.stopSpeaking());
    _scroll.dispose();
    _draft.dispose();
    _draftScroll.dispose();
    _ownedFocus?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Backgrounding stops the microphone and any answer being read aloud.
    // Words already heard stay in the box while the page lives.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _appPaused = true;
      _cancelVoice();
      _cancelSpeech();
      unawaited(_voice.stopSpeaking());
    } else if (state == AppLifecycleState.resumed) {
      _appPaused = false;
    }
  }

  // ---------------------------------------------------------------
  // Fixing
  // ---------------------------------------------------------------

  bool get _fixing => _fixingId != null;

  void _startFix(UserEntry entry) {
    if (_thinking) return;
    unawaited(_stopReading());
    if (_fixingId == entry.id) {
      // Already fixing this one: just refocus the field.
      _focusFieldEnd();
      return;
    }
    if (_listening) _endVoice();
    setState(() {
      if (_fixingId == null) {
        _keptDraft = _draft.text;
        _keptHeard = _heardInBox;
        _keptSpoke = _spoke;
        _keptMissed = _missed;
      }
      _fixingId = entry.id;
      _fixingOriginalText = entry.text;
      _draft.text = entry.text;
      _draft.selection = TextSelection.collapsed(offset: entry.text.length);
      _heardInBox = true;
      _spoke = false;
      _missed = false;
    });
    _focusFieldEnd();
  }

  void _cancelFix() {
    if (!_fixing) return;
    unawaited(_stopReading());
    // Words still being heard were meant for the fix: do not send them.
    if (_listening) _endVoice();
    setState(_endFixingRestoreDraftLocked);
  }

  void _endFixingRestoreDraftLocked() {
    _draft.text = _keptDraft;
    _draft.selection = TextSelection.collapsed(offset: _keptDraft.length);
    _heardInBox = _keptHeard;
    _spoke = _keptSpoke;
    _missed = _keptMissed;
    _fixingId = null;
    _keptDraft = '';
    _keptHeard = false;
    _keptSpoke = false;
    _keptMissed = false;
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
      final List<String> speaking = <String>[];
      for (int i = 0; i < entries.length; i++) {
        final ChatEntry entry = entries[i];
        if (!_seen.add(entry.id)) continue;
        final String? text = _speechFor(entries, i, entry);
        if (text != null && text.isNotEmpty) speaking.add(text);
      }
      for (final String text in speaking) {
        _enqueueSpeech(text);
      }
    }
    _loaded = true;
    setState(() {
      _entries = List<ChatEntry>.of(entries);
      _syncFixingLocked();
      _selected?.retainAll(entries.map((ChatEntry e) => e.id).toSet());
      if (entries.isEmpty) _selected = null;
    });
    _maybeScroll();
  }

  /// The words for a newly arrived entry, or null when it must stay quiet.
  String? _speechFor(List<ChatEntry> entries, int index, ChatEntry entry) {
    if (!widget.voice) return null;
    if (_left || _appPaused || _screenReader || _listening) return null;
    // The camera or a sheet is open on top of Talk.
    if (ModalRoute.of(context)?.isCurrent == false) return null;
    final ReadAloudWhen mode = readAloudWhenOf(
      ref.read(settingsProvider).value ?? const <String, Setting>{},
    );
    if (mode == ReadAloudWhen.never) return null;
    if (mode == ReadAloudWhen.spoken) {
      UserEntry? from;
      for (int i = index - 1; i >= 0; i--) {
        final ChatEntry before = entries[i];
        if (before is UserEntry) {
          from = before;
          break;
        }
      }
      if (from == null || !from.heard) return null;
    }
    return switch (entry) {
      TextEntry text => speakableText(text.text),
      CardEntry card => speakableCard(card),
      UserEntry() => null,
    };
  }

  /// Adds an answer to the reading queue and starts it when nothing is being
  /// read. Answers for one message play one after another.
  void _enqueueSpeech(String text) {
    _speechQueue.add(text);
    if (!_reading) unawaited(_drainSpeech());
  }

  Future<void> _drainSpeech() async {
    final int epoch = ++_speechEpoch;
    if (mounted) setState(() => _reading = true);
    while (mounted && epoch == _speechEpoch && _speechQueue.isNotEmpty) {
      final RingerMode ringer = await _ringer.read();
      if (!mounted || epoch != _speechEpoch) return;
      if (isSilentRinger(ringer)) {
        _cancelSpeech();
        return;
      }
      final String text = _speechQueue.removeAt(0);
      try {
        await _voice.speak(text);
      } catch (_) {
        // Reading aloud is optional.
      }
    }
    if (mounted && epoch == _speechEpoch) {
      setState(() => _reading = false);
    }
  }

  /// Drops queued answers and stops the voice at once.
  Future<void> _stopReading() async {
    _cancelSpeech();
    try {
      await _voice.stopSpeaking();
    } catch (_) {
      // Nothing was being read.
    }
  }

  /// Forgets what was still to be read. The voice itself is stopped by
  /// [_stopReading].
  void _cancelSpeech() {
    _speechEpoch++;
    _speechQueue.clear();
    if (_reading && mounted) setState(() => _reading = false);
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
      final ScrollPosition position = _scroll.position;
      if (position.pixels >= position.maxScrollExtent) return;
      _scroll.jumpTo(position.maxScrollExtent);
      // A lazy list estimates the end until its later rows are laid out, so
      // check again next frame and settle on the real end.
      _maybeScroll();
    });
  }

  /// Measures the floating bars after layout and updates the list padding
  /// only when a height actually changed, so the two never fight in a loop.
  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final double top = _measuredHeight(_topBarKey);
      final double bottom = _measuredHeight(_bottomBarKey);
      if ((top - _topBarHeight).abs() < 0.5 &&
          (bottom - _bottomBarHeight).abs() < 0.5) {
        return;
      }
      final bool wasAtBottom = _atBottom;
      setState(() {
        _topBarHeight = top;
        _bottomBarHeight = bottom;
      });
      // Growing controls keep the last message in view only when the person
      // was already at the end. Scrolled-up readers stay where they are.
      if (wasAtBottom) _maybeScroll();
    });
  }

  double _measuredHeight(GlobalKey key) {
    final RenderBox? box = key.currentContext?.findRenderObject() as RenderBox?;
    return box == null || !box.hasSize ? 0 : box.size.height;
  }

  void _send(String raw, {required bool heard}) {
    final String text = raw.trim();
    if (text.isEmpty) return;
    unawaited(_stopReading());
    if (_listening) _endVoice();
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
    // Whoever sends something wants to see it and its answer.
    _atBottom = true;
    setState(() {
      _heardInBox = false;
      _spoke = false;
      _missed = false;
    });
    unawaited(_assistant.send(text, heard: heard));
  }

  void _sendHint(String text) => _send(text, heard: false);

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

  Future<void> _startListening() async {
    if (_listening) return;
    _cancelSpeech();
    final int epoch = ++_voiceEpoch;
    try {
      await _voice.stopSpeaking();
    } catch (_) {
      // Nothing was being read.
    }
    if (!mounted || epoch != _voiceEpoch) return;
    _voiceFinished = false;
    final String base = _draft.text;
    setState(() {
      _listening = true;
      _level = 0;
      _missed = false;
      _voiceBase = base;
      _voiceBaseHeard = _fixing ? true : _heardInBox;
      _voiceBaseSpoke = _fixing ? false : _spoke;
      _voiceReplaces = _fixing;
      _voiceApplied = false;
    });
    _voiceSub = _voice.listen().listen(
      (VoiceEvent event) {
        if (epoch != _voiceEpoch) return;
        _onVoiceEvent(event);
      },
      onDone: () {
        if (epoch == _voiceEpoch) _voiceStreamDone();
      },
      onError: (Object _) {
        if (epoch != _voiceEpoch) return;
        _voiceProblem(
          const VoiceProblem(
            VoiceProblemKind.failed,
            "Couldn't hear you. Try again.",
          ),
        );
      },
    );
  }

  void _onVoiceEvent(VoiceEvent event) {
    if (!mounted || !_listening) return;
    switch (event) {
      case VoiceLevel():
        setState(() => _level = event.level.clamp(0.0, 1.0));
      case PartialWords():
        _showPartial(event.text);
      case Heard():
        _heard(event.text);
      case VoiceProblem():
        _voiceProblem(event);
    }
  }

  void _showPartial(String text) {
    final String words = text.trim();
    setState(() {
      _voiceApplied = _voiceApplied || words.isNotEmpty;
      _setDraftLocked(_combined(words));
    });
    _revealDraftEnd();
  }

  String _combined(String words) {
    if (words.isEmpty) return _voiceBase;
    if (_voiceReplaces) return words;
    final String base = _voiceBase.trimRight();
    if (base.isEmpty) return words;
    return '$base $words';
  }

  void _setDraftLocked(String text) {
    _draft.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Keeps the end of the text in view when speech fills the box.
  void _revealDraftEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_draftScroll.hasClients) return;
      _draftScroll.jumpTo(_draftScroll.position.maxScrollExtent);
    });
  }

  void _onDraftChanged() {
    if (_reading || _speechQueue.isNotEmpty) unawaited(_stopReading());
    final bool applied = _listening && _voiceApplied;
    if (_listening) _endVoice();
    setState(() {
      // Whatever the person typed is now the truth, including over a partial.
      _missed = false;
      if (_draft.text.trim().isEmpty) {
        _heardInBox = false;
        _spoke = false;
      } else if (applied) {
        _heardInBox = true;
        _spoke = true;
      }
    });
  }

  void _heard(String text) {
    final String words = text.trim();
    final String base = _voiceBase;
    final bool baseHeard = _voiceBaseHeard;
    final bool baseSpoke = _voiceBaseSpoke;
    final bool replaces = _voiceReplaces;
    final bool applied = _voiceApplied;
    _endVoice();
    if (words.isEmpty) {
      if (applied) {
        // Partial words were already shown: keep them rather than the base.
        setState(() {
          _heardInBox = true;
          _spoke = true;
          _missed = false;
        });
        _focusFieldEnd();
        return;
      }
      setState(() {
        _setDraftLocked(base);
        _heardInBox = baseHeard;
        _spoke = baseSpoke;
        _missed = true;
      });
      return;
    }
    final String combined = replaces
        ? words
        : () {
            final String left = base.trimRight();
            return left.isEmpty ? words : '$left $words';
          }();
    setState(() {
      _setDraftLocked(combined);
      _heardInBox = true;
      _spoke = true;
      _missed = false;
    });
    if (_sendAfterSpeaking) {
      _send(combined, heard: true);
      return;
    }
    _revealDraftEnd();
    _focusFieldEnd();
  }

  void _voiceProblem(VoiceProblem problem) {
    final bool applied = _voiceApplied;
    _endVoice();
    if (!mounted) return;
    if (applied) {
      setState(() {
        _heardInBox = true;
        _spoke = true;
      });
    }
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
    final bool applied = _voiceApplied;
    final String base = _voiceBase;
    final bool baseHeard = _voiceBaseHeard;
    final bool baseSpoke = _voiceBaseSpoke;
    _endVoice();
    setState(() {
      if (applied) {
        _heardInBox = true;
        _spoke = true;
        _missed = false;
      } else {
        _setDraftLocked(base);
        _heardInBox = baseHeard;
        _spoke = baseSpoke;
        _missed = true;
      }
    });
  }

  /// The stop button: finish with what was heard so far.
  void _finishListening() {
    if (!_listening || _voiceFinished) return;
    _voiceFinished = true;
    unawaited(_voice.finish());
  }

  /// Stops listening for good: leaving the page or backgrounding. Words
  /// already heard stay in the box.
  void _cancelVoice() {
    if (!_listening) return;
    final bool applied = _voiceApplied;
    _endVoice();
    if (!mounted) return;
    setState(() {
      if (applied) {
        _heardInBox = true;
        _spoke = true;
      }
    });
  }

  /// Drops the voice subscription and returns the note to normal.
  void _endVoice() {
    _voiceEpoch++;
    unawaited(_voiceSub?.cancel());
    _voiceSub = null;
    _voiceFinished = true;
    if (!mounted) return;
    if (_listening || _level != 0) {
      setState(() {
        _listening = false;
        _level = 0;
      });
    }
  }

  // ---------------------------------------------------------------
  // Cards
  // ---------------------------------------------------------------

  void _confirm(CardEntry card) {
    unawaited(_stopReading());
    unawaited(_assistant.confirm(card.id));
  }

  void _reject(CardEntry card) {
    unawaited(_stopReading());
    unawaited(_assistant.reject(card.id));
  }

  Future<void> _undoCard(CardEntry card) async {
    unawaited(_stopReading());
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

  // ---------------------------------------------------------------
  // Deleting messages
  // ---------------------------------------------------------------

  /// Starts picking messages, with [first] already picked when one was held.
  void _startSelecting([ChatEntry? first]) {
    unawaited(_stopReading());
    _cancelVoice();
    _cancelFix();
    _focus.unfocus();
    setState(() => _selected = <String>{if (first != null) first.id});
  }

  void _stopSelecting() => setState(() => _selected = null);

  void _select(ChatEntry entry) {
    final Set<String>? selected = _selected;
    if (selected == null) {
      unawaited(HapticFeedback.selectionClick());
      _startSelecting(entry);
      return;
    }
    setState(() {
      if (!selected.remove(entry.id)) selected.add(entry.id);
    });
  }

  bool get _allSelected => _selected?.length == _entries.length;

  void _selectAll() => setState(() {
    _selected = _allSelected
        ? <String>{}
        : _entries.map((ChatEntry e) => e.id).toSet();
  });

  Future<void> _deleteSelected() async {
    final Set<String>? selected = _selected;
    if (selected == null || selected.isEmpty) return;
    final bool addedSomething = _entries.any(
      (ChatEntry e) =>
          e is CardEntry &&
          e.state == CardState.added &&
          selected.contains(e.id),
    );
    // All means all: only the newest part of a long conversation is listed.
    final Set<String>? ids = _allSelected ? null : Set<String>.of(selected);
    _stopSelecting();
    final DeletedMessages deleted;
    try {
      deleted = await _assistant.deleteMessages(ids);
    } catch (_) {
      _toast("Couldn't delete that. Try again.");
      return;
    }
    final String done = deleted.count == 1
        ? 'Message deleted'
        : '${deleted.count} messages deleted';
    _toast(
      addedSomething ? '$done. What was added stays.' : done,
      actionLabel: 'Undo',
      onAction: () => unawaited(_restore(deleted)),
    );
  }

  Future<void> _restore(DeletedMessages deleted) async {
    try {
      await _assistant.restoreMessages(deleted);
    } catch (_) {
      _toast("Couldn't undo that. Try again.");
    }
  }

  VoidCallback? _actionFor(TextAction? action) {
    if (action == null) return null;
    return switch (action) {
      TextAction.openCamera => _leaveFor(widget.onOpenCamera),
      TextAction.openKeys => _leaveFor(widget.onOpenKeys),
      TextAction.openMemory => _leaveFor(widget.onOpenMemory),
    };
  }

  /// Puts the keyboard away before handing off to the camera or a sheet, so
  /// coming back does not force it up again.
  VoidCallback? _leaveFor(VoidCallback? next) {
    if (next == null) return null;
    return () {
      unawaited(_stopReading());
      _focus.unfocus();
      next();
    };
  }

  void Function(CardEntry card)? _editFor() {
    final void Function(CardEntry card)? next = widget.onEdit;
    if (next == null) return null;
    return (CardEntry card) {
      unawaited(_stopReading());
      _focus.unfocus();
      next(card);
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
    final MediaQueryData mq = MediaQuery.of(context);
    final Map<String, Setting> settings =
        ref.watch(settingsProvider).value ?? const <String, Setting>{};
    _screenReader = mq.accessibleNavigation;
    _sendAfterSpeaking = SettingsRepository.boolOf(
      settings,
      SettingKeys.sendAfterSpeaking,
    );
    final AuroraFaceKind face = AuroraFaceKind.fromId(
      SettingsRepository.stringOf(settings, SettingKeys.assistantFace),
    );
    final AuroraFaceMood mood = _listening
        ? AuroraFaceMood.hearing
        : _thinking
        ? AuroraFaceMood.thinking
        : AuroraFaceMood.idle;

    final double keyboard = mq.viewInsets.bottom;
    final double topOffset = mq.padding.top + 12;
    final double bottomSafe = widget.panel
        ? 16
        : math.max(26, mq.padding.bottom + 12);
    // The list runs behind both bars, right to the screen edges.
    final EdgeInsets listPadding = EdgeInsets.only(
      top: topOffset + _topBarHeight + 12,
      bottom: keyboard + _bottomBarHeight + 12,
    );
    _scheduleMeasure();
    if (keyboard != _keyboard) {
      _keyboard = keyboard;
      // The keyboard must not slide over the last message.
      if (_atBottom) _maybeScroll();
    }

    final bool offerDelete = _entries.isNotEmpty && _selected == null;
    final Widget content = BackdropGroup(
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              sortKey: const OrdinalSortKey(1),
              child: TalkChatList(
                padding: listPadding,
                controller: _scroll,
                entries: _entries,
                thinking: _thinking,
                faded: _faded,
                actionFor: _actionFor,
                onEdit: _editFor(),
                onUndo: (CardEntry card) => unawaited(_undoCard(card)),
                onConfirm: _confirm,
                onReject: _reject,
                fixingId: _fixingId,
                onFix: _startFix,
                selected: _selected,
                onSelect: _select,
              ),
            ),
          ),
          // Messages fade out under the phone's own status bar, so its clock
          // and icons stay readable.
          if (mq.padding.top > 0)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: topOffset,
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const ValueKey<String>('talk-status-fade'),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: <double>[0, mq.padding.top / topOffset, 1],
                      colors: <Color>[
                        c.ground,
                        c.ground,
                        c.ground.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 16,
            top: topOffset,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: mq.size.width - 32 - (offerDelete ? 68 : 0),
              ),
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                sortKey: const OrdinalSortKey(0),
                child: AuroraGlassPill(
                  key: _topBarKey,
                  radius: 30,
                  padding: EdgeInsets.fromLTRB(
                    6,
                    6,
                    _selected == null ? 24 : 6,
                    6,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: _selected != null
                        ? TalkSelectBar(
                            count: _selected!.length,
                            all: _allSelected,
                            onCancel: _stopSelecting,
                            onAll: _selectAll,
                            onDelete: () => unawaited(_deleteSelected()),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (widget.showBack) ...<Widget>[
                                AuroraIconButton(
                                  icon: Icon(
                                    Icons.chevron_left,
                                    size: 24,
                                    color: c.ink,
                                  ),
                                  semanticLabel: 'Back',
                                  onPressed: () {
                                    _left = true;
                                    unawaited(_stopReading());
                                    widget.onBack();
                                  },
                                  backgroundColor: Colors.transparent,
                                  foregroundColor: c.ink,
                                ),
                                const SizedBox(width: 10),
                              ] else
                                const SizedBox(width: 4),
                              AuroraFace(kind: face, size: 40, mood: mood),
                              const SizedBox(width: 10),
                              Flexible(
                                child: AuroraScriptTitle(
                                  widget.panel ? 'Talk' : 'Aurora',
                                  style: theme.text.script34,
                                ),
                              ),
                              if (_reading) ...<Widget>[
                                const SizedBox(width: 4),
                                AuroraIconButton(
                                  icon: Icon(
                                    Icons.volume_up_rounded,
                                    size: 20,
                                    color: c.ink,
                                  ),
                                  semanticLabel: 'Stop reading',
                                  onPressed: () => unawaited(_stopReading()),
                                  backgroundColor: Colors.transparent,
                                  foregroundColor: c.ink,
                                ),
                              ],
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
          if (offerDelete)
            Positioned(
              right: 16,
              top: topOffset,
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                sortKey: const OrdinalSortKey(0.5),
                child: AuroraGlassPill(
                  radius: 30,
                  padding: const EdgeInsets.all(6),
                  child: AuroraIconButton(
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 22,
                      color: c.ink,
                    ),
                    semanticLabel: 'Delete messages',
                    onPressed: _startSelecting,
                    backgroundColor: Colors.transparent,
                    foregroundColor: c.ink,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: keyboard,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              sortKey: const OrdinalSortKey(2),
              child: Padding(
                key: _bottomBarKey,
                padding: EdgeInsets.only(top: 6, bottom: bottomSafe),
                child: TalkWhileSelecting(
                  selecting: _selected != null,
                  child: TalkComposer(
                    hints: _hints,
                    listening: _listening,
                    missed: _missed,
                    spoke: _spoke,
                    level: _level,
                    draft: _draft,
                    focusNode: _focus,
                    scrollController: _draftScroll,
                    onDraftChanged: _onDraftChanged,
                    onSend: (String text) => _send(text, heard: _heardInBox),
                    onHint: _sendHint,
                    onCamera: _leaveFor(widget.onOpenCamera),
                    onSpeak: _startListening,
                    onStop: _finishListening,
                    voiceEnabled: widget.voice,
                    sendAlways: widget.panel,
                    cameraLabel: widget.panel
                        ? 'Add a photo'
                        : 'Take a food photo',
                    fixHintText: _fixing
                        ? talkFixHint(draftEmpty: _draft.text.trim().isEmpty)
                        : null,
                    onCancelFix: _fixing ? _cancelFix : null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (widget.panel) return ColoredBox(color: c.ground, child: content);
    // Back first leaves the picking, then the page.
    return PopScope(
      canPop: _selected == null,
      onPopInvokedWithResult: (bool popped, Object? _) {
        if (!popped && _selected != null) _stopSelecting();
      },
      child: Scaffold(
        backgroundColor: c.ground,
        resizeToAvoidBottomInset: false,
        body: content,
      ),
    );
  }
}
