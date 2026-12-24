/// The online account's state as a Riverpod stream, so every screen that
/// shows Aurora online watches the same thing.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../online/online_ports.dart';

/// The state of [onlineAccountProvider], or nothing when the provider is
/// null. The account always yields its current state first.
final onlineStateProvider = StreamProvider<OnlineState>((Ref ref) {
  final OnlineAccount? account = ref.watch(onlineAccountProvider);
  if (account == null) return Stream<OnlineState>.empty();
  return account.watch();
});

/// The newest state known, falling back to the account's own getter while
/// the stream warms up.
OnlineState watchOnlineState(WidgetRef ref, OnlineAccount account) =>
    ref.watch(onlineStateProvider).value ?? account.state;
