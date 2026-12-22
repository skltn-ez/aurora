/// Settings > Your data: export a copy and delete everything, behind a
/// typed-confirmation sheet. Both go through [DataPort].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'erase_sheet.dart';
import 'settings_panes_a.dart';
import 'settings_rows.dart';
import 'settings_services.dart';
import 'settings_undo.dart';
import 'settings_values.dart';

/// Settings > Your data.
class DataPane extends ConsumerWidget {
  const DataPane({super.key, required this.v});

  final SettingsValues v;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DataPort port = ref.watch(dataPortProvider);
    return settingsPaneBody(<Widget>[
      SettingsActionRow(
        label: 'Get a copy',
        sub: 'Everything except your keys',
        cta: 'Export',
        onTap: () async {
          final ScaffoldMessengerState messenger = ScaffoldMessenger.of(
            context,
          );
          final String? path = await port.exportFile();
          showSettingsToast(
            messenger,
            path == null ? "Exporting isn't available yet." : 'Export saved.',
          );
        },
      ),
      SettingsActionRow(
        label: 'Delete everything',
        sub: 'Tasks, habits, meals, money, memory and more',
        cta: 'Delete',
        danger: true,
        onTap: () => showEraseSheet(context, port: port),
      ),
    ], 'Deleting asks you first.');
  }
}
