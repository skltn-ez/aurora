/// What the screens know about "Use on your computer". The phone runs
/// [ComputerLink]; a browser runs [BrowserLink]. Both are plain interfaces so
/// screens and tests need no network.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The first port tried. When it is taken the next ones are, up to
/// [kLinkPortTries] in a row.
const int kLinkPort = 4747;
const int kLinkPortTries = 10;

/// The name of the link's socket protocol. The computer's token is offered
/// next to it, so the phone knows who asks before it opens a socket.
const String kLinkProtocol = 'aurora-link';

/// How long a code works, and how long the link stays on with no computer
/// connected when "Turn off by itself" is on.
const Duration kLinkCodeLife = Duration(minutes: 5);
const Duration kLinkIdleLimit = Duration(hours: 1);

/// A browser that typed the right code since the link was turned on.
final class LinkedComputer {
  const LinkedComputer({
    required this.id,
    required this.name,
    required this.open,
  });

  /// Random, and never the token.
  final String id;

  /// Such as "Chrome on Windows".
  final String name;

  /// Aurora is open there right now.
  final bool open;
}

enum LinkProblem { noWifi, portTaken, failed }

/// The phone side as the Settings page and the notification show it.
final class ComputerLinkState {
  const ComputerLinkState({
    this.on = false,
    this.starting = false,
    this.address,
    this.code,
    this.computers = const <LinkedComputer>[],
    this.problem,
  });

  final bool on;
  final bool starting;

  /// Such as "192.168.1.24:4747". It can change while the link is on.
  final String? address;

  /// Six digits without a space.
  final String? code;
  final List<LinkedComputer> computers;
  final LinkProblem? problem;
}

/// The phone side. Off after every start of the app: being on, the codes and
/// the connected computers are kept in memory only, never saved.
abstract interface class ComputerLink {
  ComputerLinkState get state;

  /// The current state first, then every change.
  Stream<ComputerLinkState> watch();
  Future<void> turnOn();

  /// Closes every connection and forgets every computer.
  Future<void> turnOff();
  Future<void> remove(String computerId);
}

/// Null where there is no such thing, such as in a browser.
final computerLinkProvider = Provider<ComputerLink?>((ref) => null);

enum BrowserLinkStage {
  /// Asking for the code.
  code,

  /// The code was wrong or too old.
  wrongCode,

  /// Too many wrong codes: wait for [BrowserLinkState.waitSeconds].
  wait,
  connecting,
  connected,

  /// The phone cannot be reached. The last page stays, locked.
  lost,

  /// Turned off, or this computer was removed, on the phone.
  off,
}

final class BrowserLinkState {
  const BrowserLinkState(
    this.stage, {
    this.waitSeconds = 0,
    this.lastSynced,
    this.trying = false,
  });

  final BrowserLinkStage stage;
  final int waitSeconds;

  /// When the phone was last heard from.
  final DateTime? lastSynced;

  /// In [BrowserLinkStage.lost]: a new try is running.
  final bool trying;
}

/// The browser side.
abstract interface class BrowserLink {
  BrowserLinkState get state;
  Stream<BrowserLinkState> watch();

  /// Sends the six digits.
  Future<void> connect(String code);

  /// Tries the phone again now. It also tries by itself.
  Future<void> retry();

  /// Forgets this browser on both sides and asks for a code again.
  Future<void> disconnect();
}

final browserLinkProvider = Provider<BrowserLink?>((ref) => null);
