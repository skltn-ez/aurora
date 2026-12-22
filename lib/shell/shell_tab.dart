/// The selected dock tab: 0 Today, 1 Food, 2 Money, 3 Insights.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Which tab is showing.
class ShellTab extends Notifier<int> {
  @override
  int build() => 0;

  /// Show tab [index]; out-of-range values are ignored.
  void select(int index) {
    if (index < 0 || index > 3) return;
    state = index;
  }
}

final NotifierProvider<ShellTab, int> shellTabProvider =
    NotifierProvider<ShellTab, int>(ShellTab.new);

/// Indexes of the dock tabs.
abstract final class ShellTabIndex {
  static const int today = 0;
  static const int food = 1;
  static const int money = 2;
  static const int insights = 3;
}
