/// The Settings list's 14 line icons, drawn from the design's SVG paths on a
/// 20 by 20 grid.
///
/// Only the commands those paths use are parsed: M, L, H, V, A, C, S and Z,
/// each with its lower-case relative form. Numbers run together where arc
/// flags are single digits, so an arc reads its flags one character at a time.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The design's `ICONS`, by pane id.
const Map<String, String> settingsIconPaths = <String, String>{
  'goals': 'M10 2.5a7.5 7.5 0 100 15 7.5 7.5 0 000-15M10 6.5a3.5 3.5 0 100 7 3.5 3.5 0 000-7M10 10h.01',
  'money': 'M15.500 6V4.500A1.500 1.500 0 0014 3H4.500a2 2 0 000 4H16a1.500 1.500 0 011.500 1.500v7A1.500 1.500 0 0116 17H4.500a2 2 0 01-2-2V5M14 12h.01',
  'groups': 'M3 4.500V9.700l7.300 7.300a1.400 1.400 0 002 0l4.700-4.700a1.400 1.400 0 000-2L9.700 3H4.500A1.500 1.500 0 003 4.500M6.800 6.800h.01',
  'mem': 'M5.500 3h9A1.500 1.500 0 0116 4.500V17l-6-3.800L4 17V4.500A1.500 1.500 0 015.500 3',
  'keys': 'M6.500 9a4 4 0 100 8 4 4 0 000-8M9.400 10.200L16.500 3M13.500 6l2.500 2.500',
  'talk': 'M4.500 3.500h11A1.500 1.500 0 0117 5v7a1.500 1.500 0 01-1.500 1.500H9.500L5.500 17v-3.500h-1A1.500 1.500 0 013 12V5a1.500 1.500 0 011.500-1.500M7 7.500h6M7 10h3.500',
  'suggestions': 'M7.500 14c0-1.800-2.500-2.800-2.500-6a5 5 0 0110 0c0 3.200-2.500 4.200-2.500 6zM8 17.300h4',
  'cal': 'M4.500 4.500h11A1.500 1.500 0 0117 6v9.500a1.500 1.500 0 01-1.500 1.500h-11A1.500 1.500 0 013 15.500V6a1.500 1.500 0 011.500-1.500M3 8.500h14M6.800 2.800v3M13.200 2.800v3',
  'reminders': 'M5 8.500a5 5 0 0110 0c0 4 1.500 5 1.500 5h-13S5 12.500 5 8.500M8.300 16.500a1.900 1.900 0 003.400 0',
  'today': 'M10 2.500a7.500 7.500 0 100 15 7.500 7.500 0 000-15M10 2.500v15M10 6h5.900M10 10h7.400M10 14h5.900',
  'log': 'M4 16.500V11M10 16.500V3.500M16 16.500V7.500',
  'upd': 'M10 3v9.500M6 8.800l4 4 4-4M3.500 16.800h13',
  'data': 'M10 2.500l6.500 2.300V9.500c0 4-2.700 6.700-6.500 8-3.800-1.300-6.500-4-6.500-8V4.800zM7.300 9.800l2 2 3.500-3.800',
  'web': 'M4.500 4h11A1.500 1.500 0 0117 5.500V13H3V5.500A1.500 1.500 0 014.500 4M1.500 16h17',
};

/// The cloud for the "Aurora online" Settings row. It is kept beside the
/// 13 list icons rather than inside [settingsIconPaths], which belongs to
/// the list's own order.
const String settingsOnlineIconPath =
    'M6 15.500h8.500a3.300 3.300 0 00.6-6.500A5 5 0 005.600 8 3.800 3.800 0 006 15.500';

/// The design's icon stroke: 1.7 on the 20 by 20 grid, round caps and joins.
const double settingsIconStrokeWidth = 1.7;

/// A 20 px line icon for a Settings row, drawn in [color].
class SettingsIcon extends StatelessWidget {
  const SettingsIcon({
    super.key,
    required this.path,
    required this.color,
    this.size = 20,
  });

  final String path;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _SvgPathPainter(
        path: parseSvgPath(path),
        color: color,
        scale: size / 20,
      ),
    );
  }
}

class _SvgPathPainter extends CustomPainter {
  const _SvgPathPainter({
    required this.path,
    required this.color,
    required this.scale,
  });

  final Path path;
  final Color color;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = settingsIconStrokeWidth * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.save();
    canvas.scale(scale, scale);
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SvgPathPainter old) =>
      old.path != path || old.color != color || old.scale != scale;
}

/// Parses an SVG path made of the commands used by [settingsIconPaths].
///
/// Throws a [FormatException] for any other command or a malformed number.
Path parseSvgPath(String d) => _SvgPathReader(d).parse();

class _SvgPathReader {
  _SvgPathReader(this.source);

  final String source;
  final Path path = Path();
  int _at = 0;

  double _x = 0;
  double _y = 0;
  double _startX = 0;
  double _startY = 0;
  double _lastControlX = 0;
  double _lastControlY = 0;
  String _lastCommand = '';
  bool _smoothFromCurve = false;

  Path parse() {
    while (true) {
      _skipSeparators();
      if (_at >= source.length) break;
      final String command;
      if (_isLetter(source.codeUnitAt(_at))) {
        command = source[_at];
        _at++;
      } else {
        if (_lastCommand.isEmpty) {
          throw FormatException('Path must start with a command', source, _at);
        }
        command = _lastCommand;
      }
      _run(command);
    }
    return path;
  }

  void _run(String command) {
    switch (command) {
      case 'M':
      case 'm':
        final bool relative = command == 'm';
        final double x = _number() + (relative ? _x : 0);
        final double y = _number() + (relative ? _y : 0);
        _x = _startX = x;
        _y = _startY = y;
        path.moveTo(x, y);
        while (_moreNumbers()) {
          final double nx = _number() + (relative ? _x : 0);
          final double ny = _number() + (relative ? _y : 0);
          _x = nx;
          _y = ny;
          path.lineTo(nx, ny);
        }
        _smoothFromCurve = false;
        break;
      case 'L':
      case 'l':
        final bool relative = command == 'l';
        do {
          final double nx = _number() + (relative ? _x : 0);
          final double ny = _number() + (relative ? _y : 0);
          _x = nx;
          _y = ny;
          path.lineTo(nx, ny);
        } while (_moreNumbers());
        _smoothFromCurve = false;
        break;
      case 'H':
      case 'h':
        final bool relative = command == 'h';
        do {
          _x = _number() + (relative ? _x : 0);
          path.lineTo(_x, _y);
        } while (_moreNumbers());
        _smoothFromCurve = false;
        break;
      case 'V':
      case 'v':
        final bool relative = command == 'v';
        do {
          _y = _number() + (relative ? _y : 0);
          path.lineTo(_x, _y);
        } while (_moreNumbers());
        _smoothFromCurve = false;
        break;
      case 'C':
      case 'c':
        final bool relative = command == 'c';
        do {
          final double x1 = _number() + (relative ? _x : 0);
          final double y1 = _number() + (relative ? _y : 0);
          final double x2 = _number() + (relative ? _x : 0);
          final double y2 = _number() + (relative ? _y : 0);
          final double nx = _number() + (relative ? _x : 0);
          final double ny = _number() + (relative ? _y : 0);
          path.cubicTo(x1, y1, x2, y2, nx, ny);
          _lastControlX = x2;
          _lastControlY = y2;
          _x = nx;
          _y = ny;
        } while (_moreNumbers());
        _smoothFromCurve = true;
        break;
      case 'S':
      case 's':
        final bool relative = command == 's';
        do {
          final double x1 = _smoothFromCurve ? 2 * _x - _lastControlX : _x;
          final double y1 = _smoothFromCurve ? 2 * _y - _lastControlY : _y;
          final double x2 = _number() + (relative ? _x : 0);
          final double y2 = _number() + (relative ? _y : 0);
          final double nx = _number() + (relative ? _x : 0);
          final double ny = _number() + (relative ? _y : 0);
          path.cubicTo(x1, y1, x2, y2, nx, ny);
          _lastControlX = x2;
          _lastControlY = y2;
          _x = nx;
          _y = ny;
        } while (_moreNumbers());
        _smoothFromCurve = true;
        break;
      case 'A':
      case 'a':
        final bool relative = command == 'a';
        do {
          final double rx = _number();
          final double ry = _number();
          final double rotation = _number();
          final bool largeArc = _flag();
          final bool sweep = _flag();
          final double nx = _number() + (relative ? _x : 0);
          final double ny = _number() + (relative ? _y : 0);
          _arcTo(rx, ry, rotation, largeArc, sweep, nx, ny);
        } while (_moreNumbers());
        _smoothFromCurve = false;
        break;
      case 'Z':
      case 'z':
        path.close();
        _x = _startX;
        _y = _startY;
        _smoothFromCurve = false;
        break;
      default:
        throw FormatException(
          'Unsupported SVG path command "$command"',
          source,
          _at,
        );
    }
    _lastCommand = command;
  }

  void _arcTo(
    double rx,
    double ry,
    double rotation,
    bool largeArc,
    bool sweep,
    double x,
    double y,
  ) {
    rx = rx.abs();
    ry = ry.abs();
    if (rx == 0 || ry == 0) {
      path.lineTo(x, y);
      _x = x;
      _y = y;
      return;
    }
    final double phi = rotation * math.pi / 180;
    final double cosPhi = math.cos(phi);
    final double sinPhi = math.sin(phi);
    final double dx = (_x - x) / 2;
    final double dy = (_y - y) / 2;
    final double x1 = cosPhi * dx + sinPhi * dy;
    final double y1 = -sinPhi * dx + cosPhi * dy;

    double rx2 = rx * rx;
    double ry2 = ry * ry;
    final double x1sq = x1 * x1;
    final double y1sq = y1 * y1;
    final double lambda = x1sq / rx2 + y1sq / ry2;
    if (lambda > 1) {
      final double root = math.sqrt(lambda);
      rx *= root;
      ry *= root;
      rx2 = rx * rx;
      ry2 = ry * ry;
    }

    final double numerator = rx2 * ry2 - rx2 * y1sq - ry2 * x1sq;
    final double denominator = rx2 * y1sq + ry2 * x1sq;
    final double factor =
        (largeArc == sweep ? -1 : 1) *
        math.sqrt(numerator <= 0 ? 0 : numerator / denominator);
    final double cx1 = factor * rx * y1 / ry;
    final double cy1 = factor * -ry * x1 / rx;
    final double cx = cosPhi * cx1 - sinPhi * cy1 + (_x + x) / 2;
    final double cy = sinPhi * cx1 + cosPhi * cy1 + (_y + y) / 2;

    final double ux = (x1 - cx1) / rx;
    final double uy = (y1 - cy1) / ry;
    final double vx = (-x1 - cx1) / rx;
    final double vy = (-y1 - cy1) / ry;
    final double start = _vectorAngle(1, 0, ux, uy);
    double delta = _vectorAngle(ux, uy, vx, vy);
    if (!sweep && delta > 0) delta -= 2 * math.pi;
    if (sweep && delta < 0) delta += 2 * math.pi;

    final int segments = math.max(1, (delta.abs() / (math.pi / 2)).ceil());
    final double step = delta / segments;
    final double handle = 4 / 3 * math.tan(step / 4);

    double angle = start;
    for (int i = 0; i < segments; i++) {
      final double next = angle + step;
      final double cosA = math.cos(angle);
      final double sinA = math.sin(angle);
      final double cosB = math.cos(next);
      final double sinB = math.sin(next);

      final double x0 = cx + rx * cosA * cosPhi - ry * sinA * sinPhi;
      final double y0 = cy + rx * cosA * sinPhi + ry * sinA * cosPhi;
      final double x3 = cx + rx * cosB * cosPhi - ry * sinB * sinPhi;
      final double y3 = cy + rx * cosB * sinPhi + ry * sinB * cosPhi;
      final double dax = -rx * sinA * cosPhi - ry * cosA * sinPhi;
      final double day = -rx * sinA * sinPhi + ry * cosA * cosPhi;
      final double dbx = -rx * sinB * cosPhi - ry * cosB * sinPhi;
      final double dby = -rx * sinB * sinPhi + ry * cosB * cosPhi;
      path.cubicTo(
        x0 + handle * dax,
        y0 + handle * day,
        x3 - handle * dbx,
        y3 - handle * dby,
        x3,
        y3,
      );
      angle = next;
    }
    _x = x;
    _y = y;
  }

  double _vectorAngle(double ux, double uy, double vx, double vy) {
    final double dot = ux * vx + uy * vy;
    final double lengths = math.sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy));
    if (lengths == 0) return 0;
    final double angle = math.acos((dot / lengths).clamp(-1.0, 1.0));
    return ux * vy - uy * vx < 0 ? -angle : angle;
  }

  double _number() {
    _skipSeparators();
    final int start = _at;
    if (_at < source.length && (source[_at] == '-' || source[_at] == '+')) {
      _at++;
    }
    bool digits = false;
    while (_at < source.length && _isDigit(source.codeUnitAt(_at))) {
      _at++;
      digits = true;
    }
    if (_at < source.length && source[_at] == '.') {
      _at++;
      while (_at < source.length && _isDigit(source.codeUnitAt(_at))) {
        _at++;
        digits = true;
      }
    }
    if (!digits) {
      throw FormatException('Expected a number', source, start);
    }
    return double.parse(source.substring(start, _at));
  }

  /// Arc flags are single digits and may run into the number after them.
  bool _flag() {
    _skipSeparators();
    if (_at >= source.length) {
      throw FormatException('Expected an arc flag', source, _at);
    }
    final String ch = source[_at];
    if (ch != '0' && ch != '1') {
      throw FormatException('Arc flag must be 0 or 1', source, _at);
    }
    _at++;
    return ch == '1';
  }

  bool _moreNumbers() {
    _skipSeparators();
    if (_at >= source.length) return false;
    return !_isLetter(source.codeUnitAt(_at));
  }

  void _skipSeparators() {
    while (_at < source.length) {
      final int code = source.codeUnitAt(_at);
      if (code == 0x20 ||
          code == 0x09 ||
          code == 0x0A ||
          code == 0x0D ||
          code == 0x2C) {
        _at++;
      } else {
        break;
      }
    }
  }

  static bool _isDigit(int code) => code >= 0x30 && code <= 0x39;

  static bool _isLetter(int code) =>
      (code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A);
}
