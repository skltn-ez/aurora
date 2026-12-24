/// The existing food and receipt photo flows in a centred window, reached
/// from a file chosen on the computer.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/money/money_format.dart';
import '../ui/money/money_providers.dart';
import '../ui/photo/photo_page.dart';
import '../ui/photo/photo_stages.dart';
import '../ui/photo/receipt_found.dart';
import '../ui/shared/shared.dart';
import '../ui/today/today_toast.dart';

/// Shows the food reading page in a window in the middle of the screen.
Future<void> showFoodPhotoWindow(
  BuildContext context, {
  required VoidCallback onClose,
  required VoidCallback onAdded,
  VoidCallback? onOpenKeys,
  VoidCallback? onOpenTalk,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x73000000),
    builder: (BuildContext dialogContext) {
      final AuroraColors c = AuroraTheme.of(dialogContext).colors;
      return Dialog(
        backgroundColor: const Color(0x00000000),
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 752),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: Material(
              color: c.card,
              child: PhotoPage(
                onClose: () {
                  Navigator.of(dialogContext).pop();
                  onClose();
                },
                onOpenKeys: onOpenKeys,
                onOpenTalk: onOpenTalk,
                onAdded: () {
                  Navigator.of(dialogContext).pop();
                  onAdded();
                },
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Shows the receipt reader in a window in the middle of the screen.
Future<void> showReceiptPhotoWindow(
  BuildContext context, {
  required PickedPhotoBytes photo,
  VoidCallback? onOpenKeys,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x73000000),
    builder: (BuildContext dialogContext) =>
        _ReceiptWindow(bytes: photo.bytes, onOpenKeys: onOpenKeys),
  );
}

/// Just the bytes: the web picker never keeps a file path.
final class PickedPhotoBytes {
  const PickedPhotoBytes(this.bytes);

  final Uint8List bytes;
}

class _ReceiptWindow extends ConsumerStatefulWidget {
  const _ReceiptWindow({required this.bytes, this.onOpenKeys});

  final Uint8List bytes;
  final VoidCallback? onOpenKeys;

  @override
  ConsumerState<_ReceiptWindow> createState() => _ReceiptWindowState();
}

class _ReceiptWindowState extends ConsumerState<_ReceiptWindow> {
  final TextEditingController _amount = TextEditingController();
  bool _reading = true;
  bool _adding = false;
  ReceiptFound? _receipt;
  String? _categoryId;
  String? _error;
  String? _problem;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final Assistant assistant = ref.read(assistantProvider);
    final PhotoAnswer answer = await assistant.readPhoto(
      widget.bytes,
      PhotoSubject.receipt,
    );
    if (!mounted) return;
    setState(() {
      _reading = false;
      switch (answer) {
        case ReceiptFound receipt:
          _receipt = receipt;
          _categoryId = receipt.categoryId;
          _amount.text = majorText(receipt.amountMinor);
        case PhotoProblem problem:
          _problem = problem.message;
        case FoodFound():
          _problem = 'That looks like food. Scan a receipt instead.';
        case PhotoCancelled():
          _problem = 'The photo was not read.';
      }
    });
  }

  AmountResult get _parsed => parseAmount(_amount.text);

  Future<void> _add() async {
    final ReceiptFound? receipt = _receipt;
    if (receipt == null || _adding) return;
    final AmountResult parsed = _parsed;
    if (parsed is! AmountOk) {
      setState(() => _error = (parsed as AmountError).message);
      return;
    }
    setState(() {
      _adding = true;
      _error = null;
    });
    final Assistant assistant = ref.read(assistantProvider);
    final NavigatorState navigator = Navigator.of(context);
    final BuildContext host = navigator.context;
    final String currency = ref.read(currencyProvider);
    final String? categoryId = _categoryId ?? receipt.categoryId;
    final int minor = parsed.minor;
    final AddedHandle handle;
    try {
      handle = await assistant.addReceipt(
        ReceiptFound(
          merchant: receipt.merchant,
          amountMinor: minor,
          day: receipt.day,
          categoryId: categoryId,
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _adding = false);
      if (host.mounted) {
        showTodayToast(host, message: "Couldn't add that. Try again.");
      }
      return;
    }
    if (mounted) navigator.pop();
    if (!host.mounted) return;
    final String amount = formatMinor(minor, currency: currency);
    showTodayToast(
      host,
      message: '${receipt.merchant} added, $amount',
      actionLabel: 'Undo',
      onAction: () async {
        final UndoAnswer answer;
        try {
          answer = await assistant.undoAdded(handle);
        } catch (_) {
          if (host.mounted) {
            showTodayToast(host, message: "Couldn't undo that. Try again.");
          }
          return;
        }
        if (!host.mounted) return;
        switch (answer) {
          case UndoAnswer.done:
            showTodayToast(host, message: '${receipt.merchant} removed');
          case UndoAnswer.changedSince:
            showTodayToast(
              host,
              message: 'Something newer changed it, so it was left alone',
            );
          case UndoAnswer.gone:
            showTodayToast(host, message: 'That was already taken back');
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final List<Category> cats =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final List<Category> expenses = cats
        .where((Category cat) => cat.kind == 'expense')
        .toList(growable: false);
    final String currency = ref.watch(currencyProvider);
    final String today = ref.watch(appClockProvider).today();
    final ReceiptFound? receipt = _receipt;
    final AmountResult parsed = _parsed;
    final String cta = receipt == null
        ? ''
        : parsed is AmountOk
        ? 'Add ${formatMinor(parsed.minor, currency: currency)}'
        : 'Type an amount first';

    return Dialog(
      backgroundColor: const Color(0x00000000),
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 752),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(32),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      receipt?.merchant ?? 'Scan a receipt',
                      style: theme.text.title24.copyWith(color: c.ink),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
              const SizedBox(height: 12),
              Expanded(child: _body(expenses, currency, today, cta)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(
    List<Category> expenses,
    String currency,
    String today,
    String cta,
  ) {
    if (_reading) {
      return PhotoReadingView(
        title: 'Finding the receipt',
        onCancel: () {
          ref.read(assistantProvider).cancelPhoto();
          Navigator.of(context).pop();
        },
        child: Image.memory(widget.bytes, fit: BoxFit.cover),
      );
    }
    final String? problem = _problem;
    if (problem != null) {
      return Center(
        child: AuroraEmptyState(
          inCard: true,
          icon: Icon(
            Icons.receipt_long_outlined,
            size: 26,
            color: AuroraTheme.of(context).mid,
          ),
          title: 'Not a receipt',
          message: problem,
          action: AuroraPillButton(
            label: 'Close',
            expanded: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      );
    }
    final ReceiptFound? receipt = _receipt;
    if (receipt == null) return const SizedBox.shrink();
    final String dayLabel = receipt.day == today ? 'Today' : receipt.day;
    return ReceiptFoundBody(
      dayLabel: dayLabel,
      amount: _amount,
      currency: currency,
      categories: expenses,
      categoryId: _categoryId,
      cta: cta,
      adding: _adding,
      errorText: _error,
      onAmountChanged: () => setState(() {}),
      onCategory: (String id) => setState(() => _categoryId = id),
      onAdd: _add,
    );
  }
}
