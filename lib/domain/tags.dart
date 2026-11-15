enum OwnerTag {
  self('Self'),
  spouse('Spouse'),
  family('Family'),
  joint('Joint');

  const OwnerTag(this.label);

  final String label;

  static OwnerTag? fromId(Object? id) {
    if (id is! String) return null;
    for (final tag in values) {
      if (tag.name == id) return tag;
    }
    return null;
  }
}

enum PurposeTag {
  retirement('Retirement'),
  emergency('Emergency'),
  goal('Goal'),
  growth('Growth'),
  other('Other');

  const PurposeTag(this.label);

  final String label;

  static PurposeTag? fromId(Object? id) {
    if (id is! String) return null;
    for (final tag in values) {
      if (tag.name == id) return tag;
    }
    return null;
  }
}
