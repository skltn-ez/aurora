import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Smallest height of a tap area.
const double kSmallestTap = 44;

/// Smallest width. Lower, because seven weekdays or four currencies share one
/// row of a narrow phone, side by side with no gap.
const double kSmallestTapWidth = 36;

/// Every faulty tap area on the screen now: one with no words for a screen
/// reader, or one too small for a thumb. Areas cut off by a scroll edge are
/// left out, because the visible part says nothing about their real size. Text
/// fields too: they report only the line of text, but the whole box takes taps
/// (see text_field_tap_test.dart).
List<String> tapFaults(WidgetTester tester) {
  final List<String> faults = <String>[];
  final Size screen = tester.view.physicalSize / tester.view.devicePixelRatio;

  void visit(SemanticsNode node, Matrix4 toScreen, List<Rect> edges) {
    if (node.isInvisible) return;
    final Matrix4 here = node.transform == null
        ? toScreen
        : (toScreen.clone()..multiply(node.transform!));
    final Rect rect = MatrixUtils.transformRect(here, node.rect);
    final SemanticsData data = node.getSemanticsData();
    final bool scrolls =
        data.hasAction(SemanticsAction.scrollUp) ||
        data.hasAction(SemanticsAction.scrollDown) ||
        data.hasAction(SemanticsAction.scrollLeft) ||
        data.hasAction(SemanticsAction.scrollRight);
    if (!node.isMergedIntoParent &&
        data.hasAction(SemanticsAction.tap) &&
        !data.flagsCollection.isHidden) {
      final String words = <String>[
        data.label,
        data.value,
        data.hint,
        data.tooltip,
      ].where((String s) => s.trim().isNotEmpty).join(' / ');
      final String at =
          '${rect.width.toStringAsFixed(0)}x${rect.height.toStringAsFixed(0)} '
          'at ${rect.left.toStringAsFixed(0)},${rect.top.toStringAsFixed(0)}';
      if (words.isEmpty) faults.add('no words: $at');
      final Rect? clip =
          node.parentPaintClipRect ?? node.parentSemanticsClipRect;
      final bool clipped =
          clip != null &&
          (node.rect.top <= clip.top + 1 ||
              node.rect.bottom >= clip.bottom - 1);
      final bool cut =
          clipped ||
          edges.any(
            (Rect e) =>
                rect.top <= e.top + 1 ||
                rect.bottom >= e.bottom - 1 ||
                rect.left <= e.left - 1 ||
                rect.right >= e.right + 1,
          );
      if (!cut &&
          !data.flagsCollection.isTextField &&
          (rect.width < kSmallestTapWidth - 0.01 ||
              rect.height < kSmallestTap - 0.01)) {
        faults.add('too small: "${words.replaceAll('\n', ' ')}" $at');
      }
    }
    final List<Rect> inner = scrolls ? <Rect>[...edges, rect] : edges;
    node.visitChildren((SemanticsNode child) {
      visit(child, here, inner);
      return true;
    });
  }

  for (final RenderView view in tester.binding.renderViews) {
    final SemanticsNode? root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root == null) continue;
    // The root is in physical pixels.
    final double scale = 1 / tester.view.devicePixelRatio;
    visit(root, Matrix4.diagonal3Values(scale, scale, 1), <Rect>[
      Offset.zero & screen,
    ]);
  }
  return faults;
}

/// Fails with every fault of the screen at once.
void expectReachableButtons(WidgetTester tester, String screen) {
  final List<String> faults = tapFaults(tester);
  expect(faults, isEmpty, reason: '$screen:\n${faults.join('\n')}');
}

/// The same check over the whole length of every list on the screen. Lists are
/// moved without dragging: a drag down closes a sheet.
Future<void> expectReachableButtonsThroughout(
  WidgetTester tester,
  String screen,
) async {
  final Set<String> faults = <String>{...tapFaults(tester)};
  for (final ScrollableState one
      in tester.stateList<ScrollableState>(find.byType(Scrollable)).toList()) {
    while (one.mounted && one.position.extentAfter > 0) {
      final ScrollPosition at = one.position;
      at.jumpTo((at.pixels + 300).clamp(0.0, at.maxScrollExtent));
      await tester.pump();
      faults.addAll(tapFaults(tester));
    }
    if (one.mounted) one.position.jumpTo(0);
    await tester.pump();
  }
  expect(faults, isEmpty, reason: '$screen:\n${faults.join('\n')}');
}
