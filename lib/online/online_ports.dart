/// What the screens know about "Aurora online": a copy of the data, locked
/// with the user's passphrase, that a browser can open when the phone is off.
///
/// The phone's Settings page runs on [OnlineAccount], the page in a browser
/// on [OnlineBrowser]. Both are plain interfaces so screens and tests need
/// no network. How it works inside is in `docs/ONLINE.md`.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shortest login password and passphrase.
const int kOnlinePasswordMin = 8;
const int kOnlinePassphraseMin = 12;

enum OnlineProblem {
  /// This device has no internet.
  offline,

  /// The service did not answer, or answered with an error.
  service,

  /// Wrong email or password. Never says which.
  wrongLogin,

  /// The email address was not opened from its link yet.
  notConfirmed,

  /// New logins are switched off for this copy of Aurora.
  closed,
  tooManyTries,

  /// The passphrase does not open the copy.
  wrongPassphrase,

  /// The passphrase is the login password.
  samePassword,

  /// Signed out from another device, or the login is no longer valid.
  signedOut,

  /// The copy was made by a newer Aurora than this one.
  newerApp,

  /// This device's clock is wrong by more than ten minutes.
  clock,
}

/// Thrown by every method here that can fail. Nothing was changed.
final class OnlineException implements Exception {
  const OnlineException(this.problem);

  final OnlineProblem problem;

  @override
  String toString() => 'OnlineException(${problem.name})';
}

enum OnlineStage {
  /// Not in use on this device.
  off,

  /// The first upload, a new passphrase, or getting an online copy.
  moving,

  /// On, and nothing is waiting.
  synced,

  /// On, no internet. [OnlineState.waiting] changes are kept here.
  waiting,

  /// On, but the service does not answer. It keeps trying by itself.
  failing,

  /// Signed out from another device, or the passphrase was changed there.
  signedOut,
}

/// What [OnlineStage.moving] is doing.
enum OnlineMove { firstUpload, newPassphrase, joining }

/// Whether other devices still have to be signed out.
enum OnlineSignOut {
  none,

  /// It didn't work yet and is tried again by itself.
  waiting,

  /// This phone is signed out too, so it can't until somebody signs in here.
  needsLogin,
}

final class OnlineState {
  const OnlineState({
    this.stage = OnlineStage.off,
    this.move,
    this.progress = 0,
    this.waiting = 0,
    this.lastSynced,
    this.trying = false,
    this.copyKept = false,
    this.email,
    this.signOut = OnlineSignOut.none,
  });

  final OnlineStage stage;
  final OnlineMove? move;

  /// 0 to 1 while [stage] is moving.
  final double progress;

  /// Changes made here that are not online yet.
  final int waiting;
  final DateTime? lastSynced;

  /// A try the user asked for is running.
  final bool trying;

  /// Off, but the online copy is still there.
  final bool copyKept;
  final String? email;
  final OnlineSignOut signOut;
}

final class OnlineDevice {
  const OnlineDevice({
    required this.id,
    required this.name,
    required this.seen,
    required this.browser,
    required this.me,
  });

  final String id;

  /// Such as "Chrome on Windows".
  final String name;
  final DateTime seen;
  final bool browser;
  final bool me;
}

/// What signing in found.
enum OnlineFound { nothing, copy }

/// The phone side.
abstract interface class OnlineAccount {
  /// The web address of the online Aurora, without https://.
  String get address;
  OnlineState get state;

  /// The current state first, then every change.
  Stream<OnlineState> watch();

  /// Makes a login and sends the email with the link.
  Future<void> createLogin(String email, String password);

  /// Sends that email again.
  Future<void> sendLinkAgain();

  /// Signs in. After [createLogin] and the link, [email] and [password] may
  /// be left out: the ones just typed are used, and then forgotten.
  Future<OnlineFound> signIn([String? email, String? password]);

  /// Locks everything with [passphrase] and uploads it, replacing any copy
  /// that is online. Returns once the work has started; [watch] shows it.
  Future<void> startNewCopy(String passphrase);

  /// Checks [passphrase] against the copy that is online. When this phone
  /// used that same copy before, it is simply on again and this is true.
  /// Otherwise [join] must follow.
  Future<bool> unlock(String passphrase);

  /// When the online copy was last written.
  DateTime? get copySynced;

  /// After [unlock]: keep what is here and add what is online, or with
  /// [replace] remove what is here first.
  Future<void> join({required bool replace});

  /// Locks everything again under a new passphrase. Needs internet.
  Future<void> changePassphrase(String passphrase);

  /// Tries to sync now. It also syncs by itself.
  Future<void> syncNow();
  Future<List<OnlineDevice>> devices();

  /// Null signs out every other device.
  Future<void> signOutDevice(String? id);

  /// Signs out every browser and stops. [deleteCopy] also removes the copy;
  /// when that cannot be done now, it throws and stays on.
  Future<void> turnOff({required bool deleteCopy});

  /// Tries again to sign the other devices out when [OnlineState.signOut]
  /// says that it didn't work.
  Future<void> retrySignOut();

  /// Forgets the login, the keys and everything else about Aurora online on
  /// this phone. The online copy is not touched. Throws when something could
  /// not be removed.
  Future<void> forget();
}

/// Null when this build has no online service.
final onlineAccountProvider = Provider<OnlineAccount?>((ref) => null);

enum OnlineGate {
  /// Reading what this browser remembers.
  opening,
  signIn,
  passphrase,

  /// Getting and unlocking the data. [OnlineBrowserState.progress] moves.
  loading,

  /// The app itself.
  open,

  /// Signed out from the phone.
  signedOut,

  /// The three pages an email link can open.
  newPassword,
  emailConfirmed,
  linkTooOld,
}

final class OnlineBrowserState {
  const OnlineBrowserState(
    this.gate, {
    this.progress = 0,
    this.sync = const OnlineState(),
    this.noInternet = false,
  });

  final OnlineGate gate;
  final double progress;

  /// Only while [gate] is open.
  final OnlineState sync;

  /// Signing in is not possible right now.
  final bool noInternet;
}

/// The browser side.
abstract interface class OnlineBrowser {
  OnlineBrowserState get state;
  Stream<OnlineBrowserState> watch();
  Future<void> signIn(String email, String password);
  Future<void> forgotPassword(String email);

  /// On the page the email link opened.
  Future<void> setPassword(String password);

  /// [stay] keeps this browser unlocked until it is signed out.
  Future<void> unlock(String passphrase, {required bool stay});
  Future<void> syncNow();

  /// Forgets everything in this browser. Changes that are still waiting are
  /// lost, so the screen asks first when there are any.
  Future<void> signOut();

  /// From [OnlineGate.signedOut], [OnlineGate.emailConfirmed] and
  /// [OnlineGate.linkTooOld] back to signing in.
  void toSignIn();
}

final onlineBrowserProvider = Provider<OnlineBrowser?>((ref) => null);
