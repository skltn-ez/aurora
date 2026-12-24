/// Scrollable pages and Talk always draw a scroll bar in the browser, even
/// when the browser runs on a platform Flutter would treat as a phone.
library;

import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

class WebScrollBehavior extends MaterialScrollBehavior {
  const WebScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (axisDirectionToAxis(details.direction) != Axis.vertical) return child;
    final ScrollController? controller = details.controller;
    if (controller == null) return child;
    return Scrollbar(controller: controller, child: child);
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  Set<PointerDeviceKind> get dragDevices => <PointerDeviceKind>{
    PointerDeviceKind.mouse,
    PointerDeviceKind.touch,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };
}
