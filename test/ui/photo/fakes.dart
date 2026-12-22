/// A scripted [PhotoPicker] for the Photo and receipt tests.
library;

import 'dart:convert';

import 'package:aurora/ui/photo/photo_ports.dart';

class FakePhotoPicker implements PhotoPicker {
  PickedPhoto? camera;
  PickedPhoto? gallery;
  PickedPhoto? lost;

  int cameraCalls = 0;
  int galleryCalls = 0;
  int lostCalls = 0;

  @override
  Future<PickedPhoto?> takePhoto() async {
    cameraCalls++;
    return camera;
  }

  @override
  Future<PickedPhoto?> chooseFromGallery() async {
    galleryCalls++;
    return gallery;
  }

  @override
  Future<PickedPhoto?> retrieveLostPhoto() async {
    lostCalls++;
    return lost;
  }
}

/// A real 1x1 PNG: the screens decode it with Image.memory in tests.
PickedPhoto fakePhoto({String? path}) => PickedPhoto(
  bytes: base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  ),
  path: path,
);
