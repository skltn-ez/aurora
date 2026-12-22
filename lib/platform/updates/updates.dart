/// Updates from GitHub: check the latest release, download the APK,
/// verify it is safe, and hand it to Android's installer.
///
/// Screens watch [UpdateController.state]; they never talk HTTP or
/// PackageManager themselves. Release notes are plain text — render them
/// as text, never as HTML or links.
library;

export 'src/checker.dart';
export 'src/controller.dart';
export 'src/downloader.dart';
export 'src/native.dart';
export 'src/states.dart';
export 'src/verifier.dart';
export 'src/version.dart';
