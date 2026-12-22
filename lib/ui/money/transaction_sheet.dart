/// Opens a transaction for editing. The spend sheet in the design edits in
/// place; the shared sheet writes one logged change through
/// `MoneyRepository.updateTransaction`, so Undo restores the original row —
/// bill link and creation time included (see add_money_sheet.dart).
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import 'add_money_sheet.dart';

/// Shows the add/edit sheet filled in with [tx].
Future<void> showTransactionSheet(BuildContext context, MoneyTransaction tx) {
  return showAddMoneySheet(context, existing: tx);
}
