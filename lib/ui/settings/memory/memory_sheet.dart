/// The memory sheet (AddMemory / EditMemory): the fact text, the topic
/// pills, Remember / Save, and Forget this when editing. Secret-looking
/// text gets a clear refusal that never repeats what was typed.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app_providers.dart';
import '../../../data/data.dart';
import '../../shared/shared.dart';
import '../settings_format.dart';
import '../settings_undo.dart';

/// Opens the memory sheet. [fact] edits that fact; without it a new one is
/// added.
Future<void> showMemorySheet(
  BuildContext context,
  WidgetRef ref, {
  MemoryFact? fact,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: fact == null ? 'Add a memory' : 'Change this memory',
    builder: (BuildContext sheetContext) => _MemorySheet(fact: fact),
  );
}

class _MemorySheet extends ConsumerStatefulWidget {
  const _MemorySheet({this.fact});

  final MemoryFact? fact;

  @override
  ConsumerState<_MemorySheet> createState() => _MemorySheetState();
}

class _MemorySheetState extends ConsumerState<_MemorySheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.fact?.content ?? '',
  );
  late String _topic = widget.fact?.topic ?? MemoryTopics.routine;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _from => widget.fact == null
      ? 'I use it when I plan, suggest and answer'
      : memoryFromText(widget.fact!);

  /// Maps a refused save to sheet text or a toast.
  void _refused(MemoryResult result, ScaffoldMessengerState messenger) {
    switch (result) {
      case MemorySecret():
        // Drop the refused text from the field too: a secret the user
        // pasted in should not sit in the sheet after the refusal, and
        // the error below never repeats any of it. Clear first, so the
        // onChanged that clearing fires cannot wipe the error set next.
        _text.clear();
        setState(() {
          _error =
              "I don't keep passwords, PINs or card numbers in "
              'memory.';
        });
      case MemoryOff():
        showSettingsToast(
          messenger,
          'Memory is off. Turn it on to remember things.',
        );
      case MemoryInvalid(:final reason):
        setState(() {
          _error = reason == 'too long'
              ? 'Keep it under ${MemoryRepository.maxTextLength} '
                    'characters.'
              : 'That did not look right. Try again.';
        });
      case MemoryAlreadyKnown():
        showSettingsToast(messenger, 'I already know that one.');
      case MemorySaved():
        break;
      default:
        showSettingsToast(messenger, "Couldn't save that. Try again.");
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final String text = _text.text.trim();
    if (text.isEmpty) return;
    final MemoryFact? fact = widget.fact;
    if (fact != null && fact.content == text && fact.topic == _topic) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final MemoryRepository repo = ref.read(memoryRepositoryProvider);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    MemoryResult? result;
    var action = const UndoableAction(<String>[]);
    try {
      action = await runSettingsWrite(history, () async {
        result = fact == null
            ? await repo.add(
                text: text,
                topic: _topic,
                sourceDetail: 'You added this today',
              )
            : await repo.edit(
                fact.id,
                text: text,
                topic: _topic,
                sourceDetail: 'You changed this today',
              );
      });
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showSettingsToast(messenger, "Couldn't save that. Try again.");
      }
      return;
    }
    if (!mounted) return;
    if (result is MemorySaved) {
      Navigator.of(context).pop();
      final UndoableAction? undo = action.isEmpty ? null : action;
      showSettingsToast(
        messenger,
        fact == null ? "I'll remember that" : 'Saved',
        actionLabel: undo == null ? null : 'Undo',
        onAction: undo == null
            ? null
            : settingsUndoAction(messenger, history, undo),
      );
      return;
    }
    setState(() => _busy = false);
    if (result != null) _refused(result!, messenger);
  }

  Future<void> _forget() async {
    final MemoryFact? fact = widget.fact;
    if (fact == null || _busy) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final MemoryRepository repo = ref.read(memoryRepositoryProvider);
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    var action = const UndoableAction(<String>[]);
    try {
      action = await runSettingsWrite(history, () async {
        await repo.delete(fact.id);
      });
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showSettingsToast(messenger, "Couldn't forget that. Try again.");
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    final UndoableAction? undo = action.isEmpty ? null : action;
    showSettingsToast(
      messenger,
      'Forgotten',
      actionLabel: undo == null ? null : 'Undo',
      onAction: undo == null
          ? null
          : settingsUndoAction(messenger, history, undo),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String text = _text.text.trim();
    final bool blank = text.isEmpty;
    final MemoryFact? fact = widget.fact;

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
                    fact == null ? 'Add a memory' : 'Change this memory',
                    style: theme.text.title24.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 4),
                  Text(_from, style: theme.text.body15.copyWith(color: c.mute)),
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
        const SizedBox(height: 16),
        Text(
          'What to remember',
          style: theme.text.body15.copyWith(color: c.mute),
        ),
        const SizedBox(height: 8),
        AuroraTextField(
          controller: _text,
          hintText: "I don't eat meat",
          semanticLabel: 'What to remember',
          maxLines: 2,
          onChanged: (_) => setState(() => _error = null),
          style: theme.text.input17,
          borderRadius: 18,
          minHeight: 76,
          errorText: _error,
        ),
        const SizedBox(height: 8),
        Text("It's about", style: theme.text.body15.copyWith(color: c.mute)),
        const SizedBox(height: 8),
        AuroraSegmentedOptions<String>(
          options: <AuroraSegmentedOption<String>>[
            for (final String topic in MemoryTopics.all)
              AuroraSegmentedOption<String>(
                value: topic,
                label: memoryTopicNames[topic] ?? topic,
              ),
          ],
          selected: _topic,
          onSelected: (String t) => setState(() => _topic = t),
          wrap: true,
        ),
        const SizedBox(height: 16),
        Opacity(
          opacity: blank ? 0.4 : 1,
          child: AuroraPillButton(
            label: fact == null ? 'Remember' : 'Save',
            expanded: true,
            minHeight: 56,
            onPressed: blank || _busy ? null : _save,
          ),
        ),
        if (fact != null) ...<Widget>[
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: AuroraPressable(
              onTap: _busy ? null : _forget,
              semanticLabel: 'Forget this',
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    'Forget this',
                    style: theme.text.body15.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c.red,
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
}
