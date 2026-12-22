/// A dotted numeric version such as `1.2.0`, compared part by part as
/// numbers — never as text, so `1.10.0` is newer than `1.9.0`.
library;

class Version implements Comparable<Version> {
  Version(List<int> parts) : parts = List.unmodifiable(_trimmed(parts)) {
    if (parts.isEmpty) {
      throw ArgumentError.value(parts, 'parts', 'a version needs a part');
    }
  }

  /// Drops trailing zero parts so `1.2` and `1.2.0` are the same version.
  static List<int> _trimmed(List<int> parts) {
    var end = parts.length;
    while (end > 1 && parts[end - 1] == 0) {
      end--;
    }
    return parts.sublist(0, end);
  }

  /// The numeric parts, most significant first. Missing trailing parts count
  /// as zero, so `1.2` equals `1.2.0`.
  final List<int> parts;

  static final RegExp _leadingDigits = RegExp(r'^\d+');

  /// Parses `1.2.3`, `v1.2.3` or `1.2.3-rc1` style strings. Each segment may
  /// carry a non-numeric suffix (pre-release tags); the leading digits are
  /// what count. Returns null when nothing numeric is found.
  static Version? tryParse(String text) {
    var t = text.trim();
    if (t.startsWith('v') || t.startsWith('V')) {
      t = t.substring(1);
    }
    final segments = t.split('.');
    if (segments.isEmpty || segments.length > 4) {
      return null;
    }
    final parts = <int>[];
    for (final segment in segments) {
      final match = _leadingDigits.firstMatch(segment.trim());
      if (match == null) {
        return null;
      }
      parts.add(int.parse(match.group(0)!));
    }
    return Version(parts);
  }

  static const Version zero = Version._const([0]);

  const Version._const(this.parts);

  @override
  int compareTo(Version other) {
    final n = parts.length > other.parts.length
        ? parts.length
        : other.parts.length;
    for (var i = 0; i < n; i++) {
      final a = i < parts.length ? parts[i] : 0;
      final b = i < other.parts.length ? other.parts[i] : 0;
      if (a != b) return a.compareTo(b);
    }
    return 0;
  }

  bool operator >(Version other) => compareTo(other) > 0;
  bool operator >=(Version other) => compareTo(other) >= 0;
  bool operator <(Version other) => compareTo(other) < 0;
  bool operator <=(Version other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) => other is Version && compareTo(other) == 0;

  @override
  int get hashCode => Object.hashAll(parts);

  @override
  String toString() => parts.join('.');
}
