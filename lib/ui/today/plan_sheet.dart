/// The suggestion sheet (`sheetPlan` in the design): a titled list of
/// optional rows the person ticks, then one button that applies them.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'agenda_data.dart';
import 'sheet_bits.dart';
import 'today_toast.dart';

/// A row inside a plan suggestion's payload.
class PlanRow {
  const PlanRow({
    required this.title,
    this.sub = '',
    this.day,
    this.timeMinutes,
    this.reminderLeadMinutes = 0,
    this.repeat = '',
  });

  final String title;
  final String sub;
  final String? day;
  final int? timeMinutes;
  final int reminderLeadMinutes;
  final String repeat;
}

/// Parses `payload['rows']` into [PlanRow]s. Anything malformed is skipped.
List<PlanRow> planRowsOf(Map<String, Object?>? payload) {
  final Object? raw = payload?['rows'];
  if (raw is! List) return const <PlanRow>[];
  final out = <PlanRow>[];
  for (final Object? item in raw) {
    if (item is! Map) continue;
    final String title = '${item['title'] ?? ''}'.trim();
    if (title.isEmpty) continue;
    out.add(
      PlanRow(
        title: title,
        sub: '${item['sub'] ?? ''}',
        day: item['day'] as String?,
        timeMinutes: item['timeMinutes'] is int
            ? item['timeMinutes'] as int
            : item['timeMinutes'] is num
            ? (item['timeMinutes'] as num).round()
            : null,
        reminderLeadMinutes: item['reminderLeadMinutes'] is num
            ? (item['reminderLeadMinutes'] as num).round()
            : 0,
        repeat: '${item['repeat'] ?? ''}',
      ),
    );
  }
  return out;
}

/// Opens the plan sheet for [suggestion]. Rows come from the suggestion's
/// JSON payload; the chosen ones become tasks, then the suggestion is
/// marked accepted.
Future<void> showPlanSheet(BuildContext context, Suggestion suggestion) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Suggestion',
    builder: (BuildContext sheetContext) =>
        _PlanSheet(pageContext: context, suggestion: suggestion),
  );
}

class _PlanSheet extends ConsumerStatefulWidget {
  const _PlanSheet({required this.pageContext, required this.suggestion});

  final BuildContext pageContext;
  final Suggestion suggestion;

  @override
  ConsumerState<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends ConsumerState<_PlanSheet> {
  final SheetCloseController _close = SheetCloseController();
  final Set<int> _off = <int>{};
  bool _applying = false;

  List<PlanRow> get _rows =>
      planRowsOf(decodePayload(widget.suggestion.payload));

  List<PlanRow> get _chosen => <PlanRow>[
    for (int i = 0; i < _rows.length; i++)
      if (!_off.contains(i)) _rows[i],
  ];

  String get _cta {
    final List<PlanRow> rows = _rows;
    if (rows.isEmpty) return 'Done';
    final List<PlanRow> chosen = _chosen;
    if (chosen.isEmpty) return 'Close';
    final String? override =
        decodePayload(widget.suggestion.payload)?['cta'] as String?;
    if (override != null && override.isNotEmpty) return override;
    return chosen.length == 1 ? 'Add 1' : 'Add ${chosen.length}';
  }

  Future<void> _apply() async {
    if (_applying) return;
    final List<PlanRow> chosen = _chosen;
    if (chosen.isEmpty) {
      await _close.close();
      return;
    }
    _applying = true;
    // Read the repositories before the sheet closes: ref dies with it.
    final HistoryRepository history = ref.read(historyRepositoryProvider);
    final TaskRepository tasks = ref.read(taskRepositoryProvider);
    final SuggestionRepository suggestions = ref.read(
      suggestionRepositoryProvider,
    );
    try {
      final AppClock clock = ref.read(appClockProvider);
      final String fallbackDay =
          widget.suggestion.day ?? addDays(clock.today(), 1);
      final UndoableAction action = await history.runUndoable(() async {
        for (final PlanRow row in chosen) {
          await tasks.createTask(
            title: row.title,
            day: row.day ?? fallbackDay,
            timeMinutes: row.timeMinutes,
            reminderLeadMinutes: row.reminderLeadMinutes,
            repeat: row.repeat,
            source: 'aurora',
            who: 'user',
          );
        }
        await suggestions.decide(widget.suggestion.id, 'accepted', who: 'user');
      });
      _applying = false;
      if (widget.pageContext.mounted) {
        showTodayToast(
          widget.pageContext,
          message: '${widget.suggestion.title} done',
          actionLabel: 'Undo',
          onAction: todayUndoAction(widget.pageContext, history, action),
          bottomPadding: 28,
        );
      }
      await _close.close();
    } catch (_) {
      _applying = false;
      if (widget.pageContext.mounted) {
        showTodayToast(widget.pageContext, message: 'Could not add those');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<PlanRow> rows = _rows;
    return SheetPopGuard(
      controller: _close,
      // Closing without the button leaves the suggestion open, like the
      // design's plain close; only an in-flight apply vetoes the pop.
      onClose: () async => !_applying,
      child: Column(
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
                      widget.suggestion.title,
                      style: theme.text.title24.copyWith(color: c.ink),
                    ),
                    if (widget.suggestion.body.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          widget.suggestion.body,
                          style: theme.text.body15.copyWith(color: c.mute),
                        ),
                      ),
                  ],
                ),
              ),
              SheetCloseButton(onPressed: _close.close),
            ],
          ),
          if (rows.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            for (int i = 0; i < rows.length; i++) _row(theme, c, i, rows[i]),
          ],
          const SizedBox(height: 8),
          AuroraPillButton(
            label: _cta,
            expanded: true,
            minHeight: 56,
            onPressed: _apply,
          ),
        ],
      ),
    );
  }

  Widget _row(AuroraTheme theme, AuroraColors c, int index, PlanRow row) {
    final bool on = !_off.contains(index);
    return AuroraPressable(
      onTap: () => setState(() => on ? _off.add(index) : _off.remove(index)),
      semanticLabel: row.title,
      toggled: on,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 26,
              height: 26,
              child: CustomPaint(
                painter: _PlanCheckPainter(
                  on: on,
                  fill: c.actionBlue,
                  edge: on ? c.actionBlue : c.boxEdge,
                  tick: c.white,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                row.title,
                style: theme.text.body16.copyWith(
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
            ),
            if (row.sub.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  row.sub,
                  style: theme.text.body15.copyWith(color: c.mute2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlanCheckPainter extends CustomPainter {
  const _PlanCheckPainter({
    required this.on,
    required this.fill,
    required this.edge,
    required this.tick,
  });

  final bool on;
  final Color fill;
  final Color edge;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect box = Rect.fromLTWH(1.5, 1.5, 23, 23);
    final RRect rrect = RRect.fromRectAndRadius(box, const Radius.circular(8));
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = on ? fill : const Color(0x00000000)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (!on) return;
    final Path path = Path()
      ..moveTo(7.5, 13.5)
      ..lineTo(11.5, 17.5)
      ..lineTo(19, 9);
    canvas.drawPath(
      path,
      Paint()
        ..color = tick
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _PlanCheckPainter old) =>
      old.on != on || old.fill != fill || old.edge != edge || old.tick != tick;
}
