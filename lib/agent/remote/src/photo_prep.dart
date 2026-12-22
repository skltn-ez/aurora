/// Prepares a photo before it leaves the phone.
///
/// The image is rotated to its real orientation, scaled so its long side is at
/// most [maxSide], and drawn onto a new white canvas. Copying the pixels into a
/// fresh image drops every metadata block (location, camera, time), so the
/// JPEG that is sent contains only pixels.
library;

import 'dart:typed_data';

import 'package:aurora/agent/remote/src/ai_common.dart';
import 'package:image/image.dart' as img;

const int defaultMaxSide = 1568;
const int _maxInputBytes = 30 * 1024 * 1024;
const int _maxPixels = 40 * 1000 * 1000;

PreparedPhoto preparePhoto(
  Uint8List bytes, {
  int maxSide = defaultMaxSide,
  int quality = 85,
  int maxInputBytes = _maxInputBytes,
  int maxPixels = _maxPixels,
}) {
  if (bytes.isEmpty) {
    throw const AiError(AiErrorKind.badImage);
  }
  if (bytes.length > maxInputBytes) {
    throw const AiError(AiErrorKind.imageTooLarge);
  }
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    throw const AiError(AiErrorKind.badImage);
  }
  if (decoded == null || decoded.width < 1 || decoded.height < 1) {
    throw const AiError(AiErrorKind.badImage);
  }
  if (decoded.width * decoded.height > maxPixels) {
    throw const AiError(AiErrorKind.imageTooLarge);
  }

  final img.Image oriented = img.bakeOrientation(decoded);
  final int longSide = oriented.width > oriented.height
      ? oriented.width
      : oriented.height;
  final double scale = longSide > maxSide ? maxSide / longSide : 1.0;
  final int width = (oriented.width * scale).round().clamp(1, maxSide);
  final int height = (oriented.height * scale).round().clamp(1, maxSide);

  final img.Image source = scale == 1.0
      ? oriented
      : img.copyResize(
          oriented,
          width: width,
          height: height,
          interpolation: img.Interpolation.average,
        );

  final img.Image canvas = img.Image(
    width: width,
    height: height,
    numChannels: 3,
  );
  img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(canvas, source);

  final Uint8List jpeg = img.encodeJpg(canvas, quality: quality);
  return PreparedPhoto(jpeg, width, height);
}
