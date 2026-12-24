/// Settings > Your data: export a copy, put a copy back and delete everything,
/// behind confirmation sheets. All go through [DataPort].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import 'erase_sheet.dart';
import 'restore_sheet.dart';
import 'settings_panes_a.dart';
import 'settings_rows.dart';
import 'settings_services.dart';
import 'settings_undo.dart';
import 'settings_values.dart';

/// Settings > Your data.
class DataPane extends ConsumerStatefulWidget {
  const DataPane({super.key, required this.v});

  final SettingsValues v;

  @override
  ConsumerState<DataPane> createState() => _DataPaneState();
}

class _DataPaneState extends ConsumerState<DataPane> {
  bool _busy = false;
  late final SampleData _sample = SampleData(
    ref.read(databaseProvider),
    ref.read(appClockProvider),
  );
  late final Stream<bool> _present = _sample.watchPresent();

  Future<void> _putCopy(DataPort port) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final String? json = await port.pickCopy();
      if (!mounted || json == null) return;
      final RestorePreview preview = port.previewCopy(json);
      if (!mounted) return;
      await showRestoreSheet(context, port: port, copy: json, preview: preview);
    } catch (error) {
      if (!mounted) return;
      showSettingsToast(messenger, restoreErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final DataPort port = ref.watch(dataPortProvider);
    return StreamBuilder<bool>(
      stream: _present,
      initialData: false,
      builder: (BuildContext context, AsyncSnapshot<bool> snap) {
        final bool present = snap.data ?? false;
        return settingsPaneBody(<Widget>[
          SettingsActionRow(
            label: 'Sample data',
            sub: present
                ? 'Your own entries stay when you remove it'
                : 'Made-up entries to try the screens',
            cta: present ? 'Remove' : 'Add',
            onTap: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    final ScaffoldMessengerState messenger =
                        ScaffoldMessenger.of(context);
                    try {
                      if (present) {
                        await _sample.remove();
                        showSettingsToast(messenger, 'Sample data removed');
                      } else {
                        await _sample.add();
                        showSettingsToast(messenger, 'Sample data added');
                      }
                    } catch (_) {
                      showSettingsToast(
                        messenger,
                        "Couldn't change the sample data. Try again.",
                      );
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
          ),
          SettingsActionRow(
            label: 'Get a copy',
            sub: 'Everything except your keys',
            cta: 'Export',
            onTap: () async {
              final ScaffoldMessengerState messenger = ScaffoldMessenger.of(
                context,
              );
              final ExportOutcome outcome = await port.exportFile();
              showSettingsToast(messenger, switch (outcome) {
                ExportOutcome.saved => 'Export saved.',
                ExportOutcome.closed => 'Nothing was exported.',
                ExportOutcome.failed =>
                  port.isAvailable
                      ? "Couldn't export. Try again."
                      : "Exporting isn't available yet.",
              });
            },
          ),
          SettingsActionRow(
            label: 'Put a copy back',
            sub: 'Replaces everything in Aurora now',
            cta: 'Choose',
            onTap: _busy ? null : () => _putCopy(port),
          ),
          SettingsActionRow(
            label: 'Delete everything',
            sub: 'Tasks, habits, meals, money, memory and more',
            cta: 'Delete',
            danger: true,
            onTap: () => showEraseSheet(context, port: port),
          ),
        ], 'Deleting asks you first.');
      },
    );
  }
}
