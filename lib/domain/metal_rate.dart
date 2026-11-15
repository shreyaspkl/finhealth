/// Gold or silver. The string ids match the `rates.metal` column.
enum Metal {
  gold('gold', 'Gold'),
  silver('silver', 'Silver');

  const Metal(this.id, this.label);

  final String id;
  final String label;

  static Metal? fromId(Object? id) {
    if (id is! String) return null;
    for (final metal in values) {
      if (metal.id == id) return metal;
    }
    return null;
  }
}

class MetalRate {
  const MetalRate({
    required this.metal,
    required this.perGram,
    required this.updatedAt,
  });

  final Metal metal;
  final double perGram;
  final DateTime updatedAt;

  Map<String, Object?> toMap() => {
    'metal': metal.id,
    'per_gram': perGram,
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  factory MetalRate.fromMap(Map<String, Object?> map) {
    return MetalRate(
      metal: Metal.fromId(map['metal']) ?? Metal.gold,
      perGram: (map['per_gram']! as num).toDouble(),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at']! as int),
    );
  }
}
