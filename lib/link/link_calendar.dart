/// A calendar the phone offers to the browser. Kept small on purpose: only
/// what a browser needs to show and pick calendars.
library;

final class LinkCalendar {
  const LinkCalendar({required this.id, required this.name, this.colour});

  final String id;
  final String name;

  /// An ARGB colour as the phone stores it, or null when it has none.
  final int? colour;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'colour': colour,
  };

  static LinkCalendar fromJson(Map<String, Object?> json) => LinkCalendar(
    id: json['id'] as String,
    name: json['name'] as String,
    colour: (json['colour'] as num?)?.toInt(),
  );
}
