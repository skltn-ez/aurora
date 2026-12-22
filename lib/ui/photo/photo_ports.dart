/// The camera and gallery behind a small port, so widget tests need no
/// camera and no permissions.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../app_providers.dart';
import '../../data/data.dart';

/// A photo the user picked: its bytes, and the cache file to delete later.
final class PickedPhoto {
  const PickedPhoto({required this.bytes, this.path});

  final Uint8List bytes;

  /// Where image_picker cached the file, when it gave one.
  final String? path;
}

/// Taking or choosing a photo. Every method returns null when the user backs
/// out — that is not an error.
abstract interface class PhotoPicker {
  /// Opens the camera. Null when the user closes it without shooting.
  Future<PickedPhoto?> takePhoto();

  /// Opens the photo gallery. Null when nothing was chosen.
  Future<PickedPhoto?> chooseFromGallery();

  /// A photo Android handed back through `retrieveLostData` after it closed
  /// the app while the camera was open. Null when there is none.
  Future<PickedPhoto?> retrieveLostPhoto();
}

/// The real picker: image_picker at the design's size and quality.
final class ImagePickerPhotoPicker implements PhotoPicker {
  ImagePickerPhotoPicker([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  static const int _maxWidth = 1600;
  static const int _quality = 85;

  Future<PickedPhoto?> _from(XFile? file) async {
    if (file == null) return null;
    final Uint8List bytes = await file.readAsBytes();
    return PickedPhoto(bytes: bytes, path: file.path);
  }

  @override
  Future<PickedPhoto?> takePhoto() async =>
      _from(await _pick(ImageSource.camera));

  Future<XFile?> _pick(ImageSource source) => _picker.pickImage(
    source: source,
    maxWidth: _maxWidth.toDouble(),
    imageQuality: _quality,
  );

  @override
  Future<PickedPhoto?> chooseFromGallery() async =>
      _from(await _pick(ImageSource.gallery));

  @override
  Future<PickedPhoto?> retrieveLostPhoto() async {
    final LostDataResponse lost = await _picker.retrieveLostData();
    if (lost.isEmpty) return null;
    final XFile? file = lost.file;
    if (file == null) return null;
    return PickedPhoto(bytes: await file.readAsBytes(), path: file.path);
  }
}

/// Deletes the cached photo file unless the 'keepPhotos' setting is on.
/// Never throws: a leftover cache file is harmless.
Future<void> discardPickedPhoto(
  PickedPhoto? photo, {
  required bool keep,
}) async {
  if (keep || photo?.path == null) return;
  try {
    await File(photo!.path!).delete();
  } catch (_) {
    // The cache cleans itself up eventually.
  }
}

/// Deletes the cached photo once it is no longer needed, unless the
/// 'keepPhotos' setting is on. Waits for the setting's first value, so a
/// setting that has not loaded yet is never taken as "off".
Future<void> releasePickedPhoto(WidgetRef ref, PickedPhoto? photo) async {
  if (photo?.path == null) return;
  bool keep = true;
  try {
    final Map<String, Setting> all = await ref.read(settingsProvider.future);
    keep = SettingsRepository.boolOf(
      all,
      SettingKeys.keepPhotos,
      fallback: true,
    );
  } catch (_) {
    // Without the setting, keep the file: that is the default.
  }
  await discardPickedPhoto(photo, keep: keep);
}

/// Screens read this; tests override it with a fake.
final photoPickerProvider = Provider<PhotoPicker>(
  (ref) => ImagePickerPhotoPicker(),
);
