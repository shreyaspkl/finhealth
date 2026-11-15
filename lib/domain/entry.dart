import '../core/categories.dart';

const Object _unset = Object();

class Entry {
  const Entry({
    required this.id,
    required this.name,
    required this.category,
    required this.currentValue,
    this.investedAmount,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final Category category;
  final double currentValue;
  final double? investedAmount;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  EntryType get type => category.type;

  bool get isAsset => type == EntryType.asset;

  double? get gain =>
      investedAmount == null ? null : currentValue - investedAmount!;

  double? get gainPercent {
    final invested = investedAmount;
    if (invested == null || invested <= 0) return null;
    return (currentValue - invested) / invested;
  }

  Entry copyWith({
    String? name,
    Category? category,
    double? currentValue,
    Object? investedAmount = _unset,
    Object? notes = _unset,
    DateTime? updatedAt,
  }) {
    return Entry(
      id: id,
      name: name ?? this.name,
      category: category ?? this.category,
      currentValue: currentValue ?? this.currentValue,
      investedAmount: identical(investedAmount, _unset)
          ? this.investedAmount
          : investedAmount as double?,
      notes: identical(notes, _unset) ? this.notes : notes as String?,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'category': category.name,
      'type': type.name,
      'current_value': currentValue,
      'invested_amount': investedAmount,
      'notes': notes,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory Entry.fromMap(Map<String, Object?> map) {
    return Entry(
      id: map['id']! as String,
      name: map['name']! as String,
      category: Category.fromId(map['category']! as String),
      currentValue: (map['current_value']! as num).toDouble(),
      investedAmount: (map['invested_amount'] as num?)?.toDouble(),
      notes: map['notes'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at']! as int),
    );
  }
}
