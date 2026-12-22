/// The Photo screen: pick or take a picture of food, watch it being read,
/// fix the servings and add the meal. The camera itself lives behind
/// [photoPickerProvider] so tests need no camera.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../assistant/assistant.dart';
import '../shared/shared.dart';
import '../today/today_toast.dart';
import 'photo_ports.dart';
import 'photo_result.dart';
import 'photo_stages.dart';

enum _Stage { gate, choice, reading, result }

/// Food photo page. Leaves room for the dock; [onClose] leaves the page.
class PhotoPage extends ConsumerStatefulWidget {
  const PhotoPage({
    super.key,
    required this.onClose,
    this.onOpenKeys,
    this.onOpenTalk,
    this.onAdded,
  });

  final VoidCallback onClose;
  final VoidCallback? onOpenKeys;
  final VoidCallback? onOpenTalk;

  /// Called after the meal is added, so the shell can move to Food.
  final VoidCallback? onAdded;

  @override
  ConsumerState<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends ConsumerState<PhotoPage> {
  _Stage _stage = _Stage.gate;
  PhotoReadiness _readiness = PhotoReadiness.ready;
  PickedPhoto? _photo;
  FoodFound? _found;
  List<FoodPart> _parts = const <FoodPart>[];
  MealSlot _slot = MealSlot.lunch;
  PhotoProblem? _problem;
  bool _adding = false;
  bool _added = false;
  bool _checking = true;

  Assistant get _assistant => ref.read(assistantProvider);

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    final PhotoReadiness readiness = await _assistant.photoReadiness();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _readiness = readiness;
      _stage = readiness == PhotoReadiness.ready ? _Stage.choice : _Stage.gate;
    });
    if (readiness == PhotoReadiness.ready) {
      // Android may have closed the app while the camera was open and hands
      // the photo back on the next launch.
      final PickedPhoto? lost = await ref
          .read(photoPickerProvider)
          .retrieveLostPhoto();
      if (lost != null && mounted && _stage == _Stage.choice) {
        _read(lost);
      }
    }
  }

  /// Deletes the cached file once the answer is in. The bytes stay in memory
  /// so the result can still show the photo.
  Future<void> _release() => releasePickedPhoto(ref, _photo);

  Future<void> _pick(bool camera) async {
    final PhotoPicker picker = ref.read(photoPickerProvider);
    final PickedPhoto? photo = camera
        ? await picker.takePhoto()
        : await picker.chooseFromGallery();
    // Closing the camera is a way back to the choice, not an error.
    if (photo == null || !mounted) return;
    _read(photo);
  }

  Future<void> _read(PickedPhoto photo) async {
    setState(() {
      _photo = photo;
      _stage = _Stage.reading;
      _found = null;
      _problem = null;
    });
    final PhotoAnswer answer = await _assistant.readPhoto(
      photo.bytes,
      PhotoSubject.food,
    );
    if (!mounted) return;
    await _release();
    if (!mounted) return;
    setState(() {
      switch (answer) {
        case FoodFound found:
          _found = found;
          _parts = List<FoodPart>.of(found.parts);
          _slot = _slotForNow(ref.read(appClockProvider).now());
          _stage = _Stage.result;
        case ReceiptFound():
          _problem = const PhotoProblem(
            'That looks like a receipt. Take a photo of the food instead.',
            action: TextAction.openCamera,
          );
          _stage = _Stage.gate;
        case PhotoProblem problem:
          _problem = problem;
          _stage = _Stage.gate;
        case PhotoCancelled():
          _photo = null;
          _stage = _Stage.choice;
      }
    });
  }

  /// The meal for the current time of day: morning is breakfast, midday is
  /// lunch, the evening is dinner, and the odd hour is a snack.
  static MealSlot _slotForNow(DateTime now) {
    final int minutes = now.hour * 60 + now.minute;
    if (minutes >= 4 * 60 && minutes < 11 * 60) return MealSlot.breakfast;
    if (minutes >= 11 * 60 && minutes < 16 * 60) return MealSlot.lunch;
    if (minutes >= 16 * 60 && minutes < 21 * 60) return MealSlot.dinner;
    return MealSlot.snack;
  }

  void _cancelReading() {
    _assistant.cancelPhoto();
    final PickedPhoto? photo = _photo;
    _photo = null;
    unawaited(releasePickedPhoto(ref, photo));
    if (mounted) setState(() => _stage = _Stage.choice);
  }

  void _retry() {
    if (_problem != null) {
      setState(() {
        _problem = null;
        _stage = _Stage.choice;
      });
    } else {
      _check();
    }
  }

  void _servings(FoodPart part, double value) {
    setState(() {
      _parts = <FoodPart>[
        for (final FoodPart p in _parts)
          identical(p, part) ? p.withServings(value) : p,
      ];
    });
  }

  Future<void> _add() async {
    final FoodFound? found = _found;
    if (found == null || _adding || _added) return;
    setState(() => _adding = true);
    // Toasts go through the navigator's context: it outlives this page, so
    // the Undo can still show a message after the page has closed.
    final BuildContext host = Navigator.of(context).context;
    final Assistant assistant = _assistant;
    final MealSlot slot = _slot;
    final AddedHandle handle;
    try {
      handle = await assistant.addMeal(
        FoodFound(name: found.name, parts: _parts),
        slot,
      );
    } catch (_) {
      if (mounted) setState(() => _adding = false);
      if (host.mounted) {
        showTodayToast(host, message: "Couldn't add that. Try again.");
      }
      return;
    }
    if (mounted) {
      setState(() {
        _adding = false;
        _added = true;
      });
    }
    widget.onAdded?.call();
    final String slotName = PhotoFoodResult.slotName(slot);
    if (!host.mounted) return;
    showTodayToast(
      host,
      message: '${found.name} added to $slotName',
      actionLabel: 'Undo',
      onAction: () => _undoAdded(host, assistant, handle, found.name, slotName),
    );
  }

  Future<void> _undoAdded(
    BuildContext host,
    Assistant assistant,
    AddedHandle handle,
    String name,
    String slot,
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
        showTodayToast(host, message: '$name removed from $slot');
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
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    // Loads the settings while the page is shown, so the keep-photos choice
    // is ready when a photo has been read.
    ref.watch(settingsProvider);

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // The reading view and the result carry their own close button.
            if (_stage == _Stage.gate || _stage == _Stage.choice)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
                child: Row(
                  children: <Widget>[
                    AuroraIconButton(
                      icon: Icon(Icons.close, size: 20, color: c.ink),
                      semanticLabel: 'Close',
                      onPressed: widget.onClose,
                      backgroundColor: c.card,
                      foregroundColor: c.ink,
                      iconSize: 20,
                      visualSize: 44,
                    ),
                  ],
                ),
              ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_checking) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_stage == _Stage.result && _found != null) {
      return _resultBody();
    }
    switch (_stage) {
      // The cards can be taller than the screen at large text, so they scroll.
      case _Stage.gate:
        if (_problem != null) {
          return SingleChildScrollView(
            child: PhotoProblemView(
              problem: _problem!,
              onRetry: _retry,
              onOpenKeys: widget.onOpenKeys,
              onOpenTalk: widget.onOpenTalk,
            ),
          );
        }
        return SingleChildScrollView(
          child: PhotoGateView(
            readiness: _readiness,
            onAddKey: widget.onOpenKeys == null
                ? null
                : () {
                    widget.onOpenKeys!();
                    widget.onClose();
                  },
            onTypeInstead: widget.onOpenTalk == null
                ? null
                : () {
                    widget.onOpenTalk!();
                    widget.onClose();
                  },
            onTryAgain: _check,
          ),
        );
      case _Stage.choice:
        return SingleChildScrollView(
          child: PhotoPickView(
            onCamera: () => _pick(true),
            onGallery: () => _pick(false),
          ),
        );
      case _Stage.reading:
        return PhotoReadingView(
          title: 'Finding the food on your plate',
          onCancel: _cancelReading,
          child: _photo == null
              ? const SizedBox.expand()
              : Image.memory(
                  _photo!.bytes,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                ),
        );
      case _Stage.result:
        return const SizedBox.shrink();
    }
  }

  Widget _resultBody() {
    final PickedPhoto? photo = _photo;
    final AuroraColors c = AuroraTheme.of(context).colors;
    return Stack(
      children: <Widget>[
        if (photo != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 300,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ColoredBox(
                  color: c.plate,
                  child: Image.memory(
                    photo.bytes,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: AuroraIconButton(
                    icon: Icon(Icons.close, size: 20, color: c.black),
                    semanticLabel: 'Close',
                    onPressed: widget.onClose,
                    backgroundColor: c.white,
                    foregroundColor: c.black,
                    iconSize: 20,
                    visualSize: 44,
                  ),
                ),
              ],
            ),
          ),
        Positioned.fill(
          top: 268,
          child: PhotoFoodResult(
            found: _found!,
            parts: _parts,
            slot: _slot,
            adding: _adding,
            added: _added,
            onServings: _servings,
            onSlot: (MealSlot slot) => setState(() => _slot = slot),
            onAdd: _add,
          ),
        ),
      ],
    );
  }
}
