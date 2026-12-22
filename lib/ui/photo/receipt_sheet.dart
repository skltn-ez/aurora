/// The receipt scanner sheet: take or choose a photo of a receipt, check the
/// merchant and amount, pick a category and add it with Undo.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../assistant/assistant.dart';
import '../../data/data.dart';
import '../money/money_format.dart';
import '../money/money_providers.dart';
import '../shared/shared.dart';
import '../today/today_toast.dart';
import 'photo_ports.dart';
import 'photo_stages.dart';
import 'receipt_found.dart';

enum _Stage { gate, pick, reading, found }

/// Opens the receipt scanner. [onOpenKeys] is offered when a key is needed.
Future<void> showReceiptSheet(
  BuildContext context, {
  VoidCallback? onOpenKeys,
}) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Scan a receipt',
    builder: (BuildContext sheetContext) =>
        _ReceiptSheet(onOpenKeys: onOpenKeys),
  );
}

class _ReceiptSheet extends ConsumerStatefulWidget {
  const _ReceiptSheet({this.onOpenKeys});

  final VoidCallback? onOpenKeys;

  @override
  ConsumerState<_ReceiptSheet> createState() => _ReceiptSheetState();
}

class _ReceiptSheetState extends ConsumerState<_ReceiptSheet> {
  final TextEditingController _amount = TextEditingController();

  _Stage _stage = _Stage.gate;
  bool _checking = true;
  PhotoReadiness _readiness = PhotoReadiness.ready;
  PickedPhoto? _photo;
  ReceiptFound? _receipt;
  String? _categoryId;
  String? _error;
  bool _adding = false;

  Assistant get _assistant => ref.read(assistantProvider);

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    final PhotoReadiness readiness = await _assistant.photoReadiness();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _readiness = readiness;
      _stage = readiness == PhotoReadiness.ready ? _Stage.pick : _Stage.gate;
    });
    if (readiness == PhotoReadiness.ready) {
      final PickedPhoto? lost = await ref
          .read(photoPickerProvider)
          .retrieveLostPhoto();
      if (lost != null && mounted && _stage == _Stage.pick) {
        _read(lost);
      }
    }
  }

  Future<void> _release() => releasePickedPhoto(ref, _photo);

  Future<void> _pick(bool camera) async {
    final PhotoPicker picker = ref.read(photoPickerProvider);
    final PickedPhoto? photo = camera
        ? await picker.takePhoto()
        : await picker.chooseFromGallery();
    if (photo == null || !mounted) return;
    _read(photo);
  }

  Future<void> _read(PickedPhoto photo) async {
    setState(() {
      _photo = photo;
      _stage = _Stage.reading;
      _receipt = null;
    });
    final PhotoAnswer answer = await _assistant.readPhoto(
      photo.bytes,
      PhotoSubject.receipt,
    );
    if (!mounted) return;
    await _release();
    if (!mounted) return;
    // The navigator outlives the sheet, so toasts can use its context.
    final NavigatorState navigator = Navigator.of(context);
    final BuildContext host = navigator.context;
    if (!host.mounted) return;
    switch (answer) {
      case ReceiptFound receipt:
        _amount.text = majorText(receipt.amountMinor);
        setState(() {
          _receipt = receipt;
          _categoryId = receipt.categoryId;
          _error = null;
          _stage = _Stage.found;
        });
      case PhotoProblem problem:
        // Read problems come back as a toast; the sheet goes back to pick.
        final VoidCallback? openKeys = widget.onOpenKeys;
        final bool offerKey =
            problem.action == TextAction.openKeys && openKeys != null;
        showTodayToast(
          host,
          message: problem.message,
          actionLabel: offerKey ? 'Add a key' : null,
          onAction: offerKey
              ? () {
                  openKeys();
                  navigator.pop();
                }
              : null,
        );
        setState(() {
          _photo = null;
          _stage = _Stage.pick;
        });
      case FoodFound():
        showTodayToast(
          host,
          message: 'That looks like food. Scan a receipt instead.',
        );
        setState(() {
          _photo = null;
          _stage = _Stage.pick;
        });
      case PhotoCancelled():
        setState(() {
          _photo = null;
          _stage = _Stage.pick;
        });
    }
  }

  void _cancelReading() {
    _assistant.cancelPhoto();
    final PickedPhoto? photo = _photo;
    _photo = null;
    unawaited(releasePickedPhoto(ref, photo));
    if (mounted) setState(() => _stage = _Stage.pick);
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
    // Capture everything the write and the toast need before the sheet
    // closes, because ref stops working after that.
    final Assistant assistant = _assistant;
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
      onAction: () => _undo(host, assistant, handle, receipt.merchant),
    );
  }

  Future<void> _undo(
    BuildContext host,
    Assistant assistant,
    AddedHandle handle,
    String merchant,
  ) async {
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
        showTodayToast(host, message: '$merchant removed');
      case UndoAnswer.changedSince:
        showTodayToast(
          host,
          message: 'Something newer changed it, so it was left alone',
        );
      case UndoAnswer.gone:
        showTodayToast(host, message: 'That was already taken back');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Loads the settings while the sheet is shown, so the keep-photos choice
    // is ready when a receipt has been read.
    ref.watch(settingsProvider);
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

    // The sheet's scroll view gives unbounded height, so the stages that
    // need one (the reading view, the centred cards) get a fixed share of
    // the screen instead.
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.72,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _header(),
          const SizedBox(height: 12),
          Flexible(
            child: _body(
              cats: expenses,
              currency: currency,
              today: today,
              cta: cta,
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            _stage == _Stage.found && _receipt != null
                ? _receipt!.merchant
                : 'Scan a receipt',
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
    );
  }

  Widget _body({
    required List<Category> cats,
    required String currency,
    required String today,
    required String cta,
  }) {
    if (_checking) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    switch (_stage) {
      // The cards can be taller than the sheet at large text, so they scroll.
      case _Stage.gate:
        return SingleChildScrollView(
          child: PhotoGateView(
            readiness: _readiness,
            onAddKey: widget.onOpenKeys == null
                ? null
                : () {
                    widget.onOpenKeys!();
                    Navigator.of(context).pop();
                  },
            onTryAgain: _check,
          ),
        );
      case _Stage.pick:
        return SingleChildScrollView(
          child: PhotoPickView(
            title: 'Scan a receipt',
            subtitle:
                'Take a picture of the receipt or choose one from '
                'your gallery. You check the amount before it is added.',
            onCamera: () => _pick(true),
            onGallery: () => _pick(false),
          ),
        );
      case _Stage.reading:
        return PhotoReadingView(
          title: 'Reading the receipt…',
          subtitle: 'Hold on a second',
          onCancel: _cancelReading,
          child: _photo == null
              ? const SizedBox.expand()
              : Image.memory(
                  _photo!.bytes,
                  fit: BoxFit.contain,
                  width: double.infinity,
                  height: double.infinity,
                ),
        );
      case _Stage.found:
        final ReceiptFound receipt = _receipt!;
        // Falls back to the first category when none was chosen or known.
        final String? catId = cats.any((Category cat) => cat.id == _categoryId)
            ? _categoryId
            : (cats.isEmpty ? null : cats.first.id);
        return ReceiptFoundBody(
          dayLabel: formatRelativeDay(receipt.day, today),
          amount: _amount,
          currency: currency,
          categories: cats,
          categoryId: catId,
          cta: cta,
          adding: _adding,
          errorText: _error,
          onAmountChanged: () => setState(() => _error = null),
          onCategory: (String id) => setState(() => _categoryId = id),
          onAdd: _add,
        );
    }
  }
}
