import 'dart:async';

import 'package:aurora/online/online_ports.dart';

/// A scriptable [OnlineAccount] for widget tests. It never touches the
/// network or secure storage and records every call.
final class FakeOnlineAccount implements OnlineAccount {
  FakeOnlineAccount({
    this.address = 'aurora.example.com',
    this.state = const OnlineState(),
    this.found = OnlineFound.copy,
    this.unlockResult = true,
    this.copySynced,
    List<OnlineDevice> devices = const <OnlineDevice>[],
    this.createLoginError,
    this.sendLinkAgainError,
    this.signInError,
    this.startNewCopyError,
    this.unlockError,
    this.changePassphraseError,
    this.joinError,
    this.turnOffError,
    this.signOutError,
    this.syncError,
  }) : _devices = List<OnlineDevice>.of(devices);

  @override
  final String address;

  @override
  OnlineState state;

  OnlineFound found;
  bool unlockResult;

  @override
  DateTime? copySynced;

  List<OnlineDevice> _devices;

  OnlineException? createLoginError;
  OnlineException? sendLinkAgainError;
  OnlineException? signInError;
  OnlineException? startNewCopyError;
  OnlineException? unlockError;
  OnlineException? changePassphraseError;
  OnlineException? joinError;
  OnlineException? turnOffError;
  OnlineException? signOutError;
  OnlineException? syncError;

  /// When set, every call waits on this before answering. Used to hold the
  /// sheet in its "One moment…" state.
  Completer<void>? gate;

  final StreamController<OnlineState> _changes =
      StreamController<OnlineState>.broadcast();

  final List<String> calls = <String>[];
  String? email;
  String? password;
  String? passphrase;
  bool? joinedReplace;
  bool? turnedOffDelete;
  String? signedOutId;
  int deviceCalls = 0;

  @override
  Stream<OnlineState> watch() async* {
    yield state;
    yield* _changes.stream;
  }

  void emit(OnlineState next) {
    state = next;
    _changes.add(next);
  }

  void setDevices(List<OnlineDevice> devices) => _devices = devices;

  Future<void> _wait() async {
    final Completer<void>? g = gate;
    if (g != null) await g.future;
  }

  void _throw(OnlineException? e) {
    if (e != null) throw e;
  }

  @override
  Future<void> createLogin(String email, String password) async {
    calls.add('createLogin');
    this.email = email;
    this.password = password;
    await _wait();
    _throw(createLoginError);
  }

  @override
  Future<void> sendLinkAgain() async {
    calls.add('sendLinkAgain');
    await _wait();
    _throw(sendLinkAgainError);
  }

  @override
  Future<OnlineFound> signIn([String? email, String? password]) async {
    calls.add('signIn');
    if (email != null) this.email = email;
    if (password != null) this.password = password;
    await _wait();
    _throw(signInError);
    return found;
  }

  @override
  Future<void> startNewCopy(String passphrase) async {
    calls.add('startNewCopy');
    this.passphrase = passphrase;
    await _wait();
    _throw(startNewCopyError);
  }

  @override
  Future<bool> unlock(String passphrase) async {
    calls.add('unlock');
    this.passphrase = passphrase;
    await _wait();
    _throw(unlockError);
    return unlockResult;
  }

  @override
  Future<void> join({required bool replace}) async {
    calls.add('join');
    joinedReplace = replace;
    await _wait();
    _throw(joinError);
  }

  @override
  Future<void> changePassphrase(String passphrase) async {
    calls.add('changePassphrase');
    this.passphrase = passphrase;
    await _wait();
    _throw(changePassphraseError);
  }

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
    await _wait();
    _throw(syncError);
  }

  @override
  Future<List<OnlineDevice>> devices() async {
    deviceCalls++;
    return List<OnlineDevice>.of(_devices);
  }

  @override
  Future<void> signOutDevice(String? id) async {
    calls.add('signOutDevice');
    signedOutId = id;
    _devices = id == null
        ? <OnlineDevice>[]
        : <OnlineDevice>[
            for (final OnlineDevice d in _devices)
              if (d.id != id) d,
          ];
    await _wait();
    _throw(signOutError);
  }

  @override
  Future<void> turnOff({required bool deleteCopy}) async {
    calls.add('turnOff');
    turnedOffDelete = deleteCopy;
    await _wait();
    _throw(turnOffError);
  }

  @override
  Future<void> retrySignOut() async => calls.add('retrySignOut');

  OnlineException? forgetError;

  @override
  Future<void> forget() async {
    calls.add('forget');
    _throw(forgetError);
  }

  Future<void> close() => _changes.close();
}
