/// The "AI agent" / "Voice" picker sheet for Settings > Your own keys: one
/// plain list of services, a tick on the one in use, and a Change button
/// for services that have a saved key or are a saved own service.
///
/// The sheet only closes with the person's choice; the pane then does the
/// pick or opens the change sheet with its own, still mounted, context.
library;

import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'own_service_rows.dart';

/// What the pane should do after the picker closes.
enum ServicePickerAction { choose, change }

/// A tap in the picker: either choose [id] at once or open its change sheet.
@immutable
class ServicePickerResult {
  const ServicePickerResult(this.id, this.action);

  final String id;
  final ServicePickerAction action;
}

/// Opens the picker. [selectedId] gets the tick. Returns null when the
/// person closes the sheet without a choice.
Future<ServicePickerResult?> showServicePickerSheet(
  BuildContext context, {
  required String title,
  required String explanation,
  required List<ServiceChoice> choices,
  required String selectedId,
}) {
  return showAuroraBottomSheet<ServicePickerResult>(
    context: context,
    semanticLabel: title,
    builder: (BuildContext _) => _ServicePickerSheet(
      title: title,
      explanation: explanation,
      choices: choices,
      selectedId: selectedId,
    ),
  );
}

class _ServicePickerSheet extends StatelessWidget {
  const _ServicePickerSheet({
    required this.title,
    required this.explanation,
    required this.choices,
    required this.selectedId,
  });

  final String title;
  final String explanation;
  final List<ServiceChoice> choices;
  final String selectedId;

  void _close(
    BuildContext context,
    ServiceChoice choice,
    ServicePickerAction action,
  ) {
    Navigator.of(context).pop(ServicePickerResult(choice.id, action));
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                style: theme.text.title24.copyWith(color: c.ink),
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
        const SizedBox(height: 4),
        Text(explanation, style: theme.text.body15.copyWith(color: c.mute)),
        const SizedBox(height: 8),
        for (final ServiceChoice choice in choices) ...<Widget>[
          const SizedBox(height: 4),
          _ServiceRow(
            choice: choice,
            selected: choice.id == selectedId,
            onChoose: () => _close(context, choice, ServicePickerAction.choose),
          ),
        ],
      ],
    );
  }
}

/// One row: the service (a button with selected semantics and a tick when
/// it is in use) and, for saved keys and own services, its own Change
/// button for screen readers.
class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.choice,
    required this.selected,
    required this.onChoose,
  });

  final ServiceChoice choice;
  final bool selected;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final String label = choice.detail.isEmpty
        ? choice.name
        : '${choice.name}, ${choice.detail}';
    return Row(
      children: <Widget>[
        Expanded(
          child: AuroraPressable(
            onTap: onChoose,
            semanticLabel: label,
            selected: selected,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            choice.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.text.button17.copyWith(color: c.ink),
                          ),
                          if (choice.detail.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              choice.detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.text.body15.copyWith(color: c.mute2),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (selected) ...<Widget>[
                      const SizedBox(width: 8),
                      Icon(Icons.check, size: 20, color: c.ink),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (choice.canChange) ...<Widget>[
          const SizedBox(width: 8),
          _ChangeButton(
            name: choice.name,
            onTap: () => Navigator.of(
              context,
            ).pop(ServicePickerResult(choice.id, ServicePickerAction.change)),
          ),
        ],
      ],
    );
  }
}

class _ChangeButton extends StatelessWidget {
  const _ChangeButton({required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: 'Change $name',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.soft,
            borderRadius: BorderRadius.circular(theme.radii.r22),
          ),
          child: Text(
            'Change',
            style: theme.text.body15.copyWith(
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
        ),
      ),
    );
  }
}
