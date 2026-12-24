/// Two balanced columns for the laptop layout, like the design's `.pg main`.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// One section of a laptop page: a card, a header or a group of controls.
///
/// A [wide] section spans both columns. The order of the sections is kept for
/// reading and keyboard focus even though the layout places them in two
/// columns.
class AuroraColumnSection {
  const AuroraColumnSection(this.child, {this.wide = false});

  final Widget child;
  final bool wide;
}

/// Lays the sections of a laptop page into two balanced columns.
///
/// Columns are filled in section order, first column then second, and the
/// split is chosen where the two column heights are closest. Sections are
/// never broken across columns. A wide section spans the whole width and
/// splits the normal flow either side of it. Below [minTwoColumnWidth] it
/// falls back to a single column.
class AuroraColumns extends StatelessWidget {
  const AuroraColumns({
    super.key,
    required this.sections,
    this.columnGap = 16,
    this.rowGap = 14,
    this.minTwoColumnWidth = 600,
  });

  final List<AuroraColumnSection> sections;
  final double columnGap;
  final double rowGap;
  final double minTwoColumnWidth;

  @override
  Widget build(BuildContext context) {
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: _AuroraColumnsRender(
        sections: <AuroraColumnSection>[
          for (int i = 0; i < sections.length; i++)
            AuroraColumnSection(
              FocusTraversalOrder(
                order: NumericFocusOrder(i.toDouble()),
                child: sections[i].child,
              ),
              wide: sections[i].wide,
            ),
        ],
        columnGap: columnGap,
        rowGap: rowGap,
        minTwoColumnWidth: minTwoColumnWidth,
      ),
    );
  }
}

class _AuroraColumnsRender extends MultiChildRenderObjectWidget {
  const _AuroraColumnsRender({
    required this.sections,
    required this.columnGap,
    required this.rowGap,
    required this.minTwoColumnWidth,
  });

  final List<AuroraColumnSection> sections;
  final double columnGap;
  final double rowGap;
  final double minTwoColumnWidth;

  @override
  List<Widget> get children => <Widget>[
    for (final AuroraColumnSection section in sections) section.child,
  ];

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderAuroraColumns(
      wide: <bool>[for (final AuroraColumnSection s in sections) s.wide],
      columnGap: columnGap,
      rowGap: rowGap,
      minTwoColumnWidth: minTwoColumnWidth,
    );
  }

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    final _RenderAuroraColumns columns = renderObject as _RenderAuroraColumns;
    columns
      ..wide = <bool>[for (final AuroraColumnSection s in sections) s.wide]
      ..columnGap = columnGap
      ..rowGap = rowGap
      ..minTwoColumnWidth = minTwoColumnWidth;
  }
}

class _ColumnParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderAuroraColumns extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ColumnParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ColumnParentData> {
  _RenderAuroraColumns({
    required this._wide,
    required this._columnGap,
    required this._rowGap,
    required this._minTwoColumnWidth,
  });

  List<bool> _wide;
  double _columnGap;
  double _rowGap;
  double _minTwoColumnWidth;

  set wide(List<bool> value) {
    if (_sameBools(_wide, value)) return;
    _wide = value;
    markNeedsLayout();
  }

  set columnGap(double value) {
    if (_columnGap == value) return;
    _columnGap = value;
    markNeedsLayout();
  }

  set rowGap(double value) {
    if (_rowGap == value) return;
    _rowGap = value;
    markNeedsLayout();
  }

  set minTwoColumnWidth(double value) {
    if (_minTwoColumnWidth == value) return;
    _minTwoColumnWidth = value;
    markNeedsLayout();
  }

  static bool _sameBools(List<bool> a, List<bool> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  bool _isWide(int index) => index < _wide.length && _wide[index];

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ColumnParentData) {
      child.parentData = _ColumnParentData();
    }
  }

  @override
  void performLayout() {
    final double width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : constraints.minWidth;
    final bool twoColumns = width >= _minTwoColumnWidth;
    final double columnWidth = twoColumns
        ? ((width - _columnGap) / 2).clamp(0.0, double.infinity)
        : width;

    final List<RenderBox> items = <RenderBox>[];
    int index = 0;
    for (
      RenderBox? child = firstChild;
      child != null;
      child = childAfter(child), index++
    ) {
      final bool wide = twoColumns && _isWide(index);
      final double itemWidth = wide ? width : columnWidth;
      child.layout(
        BoxConstraints(minWidth: itemWidth, maxWidth: itemWidth),
        parentUsesSize: true,
      );
      items.add(child);
    }

    double y = 0;
    bool firstSegment = true;

    if (!twoColumns) {
      for (final RenderBox child in items) {
        if (child.size.height <= 0) continue;
        if (!firstSegment) y += _rowGap;
        (child.parentData! as _ColumnParentData).offset = Offset(0, y);
        y += child.size.height;
        firstSegment = false;
      }
      size = constraints.constrain(Size(width, y));
      return;
    }

    index = 0;
    while (index < items.length) {
      final bool wide = _isWide(index);
      if (wide) {
        final RenderBox child = items[index];
        if (child.size.height > 0) {
          if (!firstSegment) y += _rowGap;
          (child.parentData! as _ColumnParentData).offset = Offset(0, y);
          y += child.size.height;
          firstSegment = false;
        }
        index++;
        continue;
      }

      final int start = index;
      while (index < items.length && !_isWide(index)) {
        index++;
      }
      final List<RenderBox> run = items.sublist(start, index);
      final int split = _bestSplit(run);
      double leftY = 0;
      double rightY = 0;
      for (int i = 0; i < run.length; i++) {
        final RenderBox child = run[i];
        final _ColumnParentData data = child.parentData! as _ColumnParentData;
        if (child.size.height <= 0) continue;
        if (i < split) {
          if (leftY > 0) leftY += _rowGap;
          data.offset = Offset(0, y + leftY);
          leftY += child.size.height;
        } else {
          if (rightY > 0) rightY += _rowGap;
          data.offset = Offset(columnWidth + _columnGap, y + rightY);
          rightY += child.size.height;
        }
      }
      final double runHeight = leftY > rightY ? leftY : rightY;
      if (runHeight > 0) {
        if (!firstSegment) y += _rowGap;
        y += runHeight;
        firstSegment = false;
      }
    }

    size = constraints.constrain(Size(width, y));
  }

  double _heightOf(List<RenderBox> run, int from, int to) {
    double height = 0;
    for (int i = from; i < to; i++) {
      final double child = run[i].size.height;
      if (child <= 0) continue;
      if (height > 0) height += _rowGap;
      height += child;
    }
    return height;
  }

  int _bestSplit(List<RenderBox> run) {
    int best = run.length;
    double bestDiff = double.infinity;
    double bestLeft = -1;
    for (int split = 0; split <= run.length; split++) {
      final double left = _heightOf(run, 0, split);
      final double right = _heightOf(run, split, run.length);
      final double diff = (left - right).abs();
      if (diff < bestDiff - 0.001 ||
          ((diff - bestDiff).abs() <= 0.001 && left > bestLeft)) {
        best = split;
        bestDiff = diff;
        bestLeft = left;
      }
    }
    return best;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }
}

/// A laptop page's vertical scroll area: a visible scroll bar and either two
/// balanced columns or one narrow column.
class AuroraLaptopScroll extends StatefulWidget {
  const AuroraLaptopScroll({
    super.key,
    required this.sections,
    // The last lines can be scrolled clear of the Talk button.
    this.padding = const EdgeInsets.fromLTRB(20, 24, 20, 96),
    this.columnGap = 16,
    this.rowGap = 14,
    this.minTwoColumnWidth = 600,
  });

  final List<AuroraColumnSection> sections;
  final EdgeInsetsGeometry padding;
  final double columnGap;
  final double rowGap;
  final double minTwoColumnWidth;

  @override
  State<AuroraLaptopScroll> createState() => _AuroraLaptopScrollState();
}

class _AuroraLaptopScrollState extends State<AuroraLaptopScroll> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _controller,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _controller,
        padding: widget.padding,
        child: AuroraColumns(
          sections: widget.sections,
          columnGap: widget.columnGap,
          rowGap: widget.rowGap,
          minTwoColumnWidth: widget.minTwoColumnWidth,
        ),
      ),
    );
  }
}

/// Makes a sideways list draggable with a mouse as well as a finger.
class AuroraHorizontalScroll extends StatelessWidget {
  const AuroraHorizontalScroll({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ScrollBehavior behavior = ScrollConfiguration.of(context).copyWith(
      dragDevices: const <PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      },
    );
    return ScrollConfiguration(behavior: behavior, child: child);
  }
}
