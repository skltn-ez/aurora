/// On a computer there is no camera: both entry points open the file
/// chooser, and picked files are read into memory so nothing is written to
/// the computer's disk.
library;

import 'package:file_selector/file_selector.dart';

import '../ui/photo/photo_ports.dart';

/// A picked file to hand to the existing photo screens.
typedef PhotoChooser = Future<PickedPhoto?> Function();

final class BrowserPhotoPicker implements PhotoPicker {
  BrowserPhotoPicker({PhotoChooser? choose}) : _choose = choose ?? _pickFile;

  final PhotoChooser _choose;
  PickedPhoto? _queued;

  static const XTypeGroup _images = XTypeGroup(
    label: 'Images',
    mimeTypes: <String>['image/jpeg', 'image/png', 'image/webp', 'image/heic'],
    extensions: <String>['jpg', 'jpeg', 'png', 'webp', 'heic'],
  );

  static Future<PickedPhoto?> _pickFile() async {
    final XFile? file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[_images],
    );
    if (file == null) return null;
    return PickedPhoto(bytes: await file.readAsBytes());
  }

  /// Opens the computer's file chooser. Never a camera.
  Future<PickedPhoto?> choose() => _choose();

  /// Gives the next screen the file that was just chosen, as if Android had
  /// handed it back after the app was closed.
  void queue(PickedPhoto photo) {
    _queued = photo;
  }

  @override
  Future<PickedPhoto?> takePhoto() => choose();

  @override
  Future<PickedPhoto?> chooseFromGallery() => choose();

  @override
  Future<PickedPhoto?> retrieveLostPhoto() async {
    final PickedPhoto? photo = _queued;
    _queued = null;
    return photo;
  }
}
