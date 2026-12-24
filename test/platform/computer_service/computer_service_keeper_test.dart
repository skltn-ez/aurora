import 'dart:async';

import 'package:aurora/link/link_ports.dart';
import 'package:aurora/platform/computer_service/computer_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final class _FakeLink implements ComputerLink {
  _FakeLink([ComputerLinkState initial = const ComputerLinkState()])
    : _state = initial;

  ComputerLinkState _state;
  final StreamController<ComputerLinkState> _changes =
      StreamController<ComputerLinkState>.broadcast();
  int turnOns = 0;
  int turnOffs = 0;
  final List<String> removed = <String>[];

  @override
  ComputerLinkState get state => _state;

  @override
  Stream<ComputerLinkState> watch() {
    late StreamController<ComputerLinkState> controller;
    StreamSubscription<ComputerLinkState>? changes;
    controller = StreamController<ComputerLinkState>.broadcast(
      onListen: () {
        controller.add(_state);
        changes = _changes.stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  void emit(ComputerLinkState next) {
    _state = next;
    _changes.add(next);
  }

  @override
  Future<void> turnOn() async {
    turnOns++;
    emit(const ComputerLinkState(on: true, starting: true));
  }

  @override
  Future<void> turnOff() async {
    turnOffs++;
    if (_state.on || _state.starting) emit(const ComputerLinkState());
  }

  @override
  Future<void> remove(String computerId) async => removed.add(computerId);

  Future<void> close() => _changes.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('test.computer_service');
  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late _FakeLink link;
  late List<MethodCall> calls;
  late ComputerServiceKeeper keeper;

  Future<void> waitFor(bool Function() condition) async {
    for (int i = 0; i < 200; i++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    fail('condition was not met');
  }

  setUp(() {
    calls = <MethodCall>[];
    link = _FakeLink();
    computerServiceFailed.value = false;
    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return true;
    });
    keeper = ComputerServiceKeeper(link: link, channel: channel);
  });

  tearDown(() async {
    keeper.dispose();
    messenger().setMockMethodCallHandler(channel, null);
    computerServiceFailed.value = false;
    await link.close();
  });

  const ComputerLinkState waiting = ComputerLinkState(
    on: true,
    address: '192.168.1.24:4747',
    code: '482913',
  );

  test('starts the service once the address is ready', () async {
    keeper.start();
    await waitFor(() => calls.isEmpty);

    link.emit(waiting);
    await waitFor(() => calls.length == 1);
    expect(calls.single.method, 'start');
    expect(calls.single.arguments, <String, Object?>{
      'address': '192.168.1.24:4747',
      'open': false,
      'computer': null,
    });
  });

  test('does not start while getting ready', () async {
    link.emit(const ComputerLinkState(on: true, starting: true));
    keeper.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls, isEmpty);

    link.emit(waiting);
    await waitFor(() => calls.length == 1);
    expect(calls.single.method, 'start');
  });

  test('updates when a computer opens or closes', () async {
    keeper.start();
    link.emit(waiting);
    await waitFor(() => calls.length == 1);

    link.emit(
      const ComputerLinkState(
        on: true,
        address: '192.168.1.24:4747',
        code: '482913',
        computers: <LinkedComputer>[
          LinkedComputer(id: 'c1', name: 'Chrome on Windows', open: true),
        ],
      ),
    );
    await waitFor(() => calls.length == 2);
    expect(calls.last.method, 'update');
    expect(calls.last.arguments, <String, Object?>{
      'address': '192.168.1.24:4747',
      'open': true,
      'computer': 'Chrome on Windows',
    });

    link.emit(
      const ComputerLinkState(
        on: true,
        address: '192.168.1.24:4747',
        code: '482913',
        computers: <LinkedComputer>[
          LinkedComputer(id: 'c1', name: 'Chrome on Windows', open: false),
        ],
      ),
    );
    await waitFor(() => calls.length == 3);
    expect(calls.last.arguments, <String, Object?>{
      'address': '192.168.1.24:4747',
      'open': false,
      'computer': null,
    });
  });

  test('stops the service when the link turns off', () async {
    keeper.start();
    link.emit(waiting);
    await waitFor(() => calls.length == 1);

    link.emit(const ComputerLinkState());
    await waitFor(() => calls.length == 2);
    expect(calls.last.method, 'stop');
  });

  test('turns the link off when the notification says Turn off', () async {
    keeper.start();
    link.emit(waiting);
    await waitFor(() => calls.length == 1);

    final Completer<void> done = Completer<void>();
    await messenger().handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(const MethodCall('turnOff')),
      (_) => done.complete(),
    );
    await done.future;
    await waitFor(() => link.turnOffs == 1);
    expect(link.state.on, isFalse);
    // The service stopped itself, so the keeper does not send another stop.
    expect(calls.where((MethodCall c) => c.method == 'stop'), isEmpty);
  });

  test('turns the link off when the service cannot start', () async {
    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      throw PlatformException(code: 'computer_service_failed');
    });
    keeper.start();
    link.emit(waiting);
    await waitFor(() => link.turnOffs == 1);
    expect(link.state.on, isFalse);
    expect(computerServiceFailed.value, isTrue);
    expect(calls.map((MethodCall c) => c.method), <String>['start']);
  });

  test('a failed start can be tried again', () async {
    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      throw PlatformException(code: 'computer_service_failed');
    });
    keeper.start();
    link.emit(waiting);
    await waitFor(() => computerServiceFailed.value);

    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return true;
    });
    link.emit(const ComputerLinkState());
    link.emit(waiting);
    await waitFor(
      () => calls.where((MethodCall c) => c.method == 'start').length == 2,
    );
    expect(computerServiceFailed.value, isFalse);
  });

  test('a stop failure does not throw', () async {
    keeper.start();
    link.emit(waiting);
    await waitFor(() => calls.length == 1);

    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      throw PlatformException(code: 'computer_service_failed');
    });
    link.emit(const ComputerLinkState());
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(link.turnOffs, 0);
  });
}
