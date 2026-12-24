/// Marks the laptop layout of the browser version: a menu on the left, the
/// page in two columns, Talk on the right. Phones never have it, so every
/// screen keeps its phone layout unless this is above it.
library;

import 'package:flutter/widgets.dart';

class LaptopLayout extends InheritedWidget {
  const LaptopLayout({super.key, required super.child});

  /// True inside the laptop layout.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LaptopLayout>() != null;

  @override
  bool updateShouldNotify(LaptopLayout oldWidget) => false;
}
