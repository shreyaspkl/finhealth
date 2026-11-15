import '../core/categories.dart';
import '../core/dates.dart';
import 'tags.dart';

const Object _unset = Object();

enum ValueMode {
  manual('manual'),
  weight('weight'),
  accrual('accrual');

  const ValueMode(this.id);

  final String id;

  static ValueMode fromId(Object? id) {
    if (id is! String) return ValueMode.manual;
    for (final mode in values) {
      if (mode.id == id) return mode;
    }
    return ValueMode.manual;
  }
}

class Entry {
  Entry({
    required this.id,
    required this.name,
    required this.category,
    required this.currentValue,
    this.investedAmount,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.valueMode = ValueMode.manual,
    DateTime? valueUpdatedAt,
    this.startDate,
    this.maturityDate,
    this.interestRate,
    this.installmentAmount,
    this.quantityGrams,
    this.emi,
    this.remind = false,
    this.owner,
    this.purpose,
  }) : valueUpdatedAt = valueUpdatedAt ?? updatedAt;

  final String id;
  final String name;
  final Category category;
  final double currentValue;
  final double? investedAmount;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// How `currentValue` is interpreted. `currentValue` remains the cached value.
  final ValueMode valueMode;

  /// When the value was last changed or explicitly confirmed. Used for the
  /// stale marker; editing notes/tags does not change it.
  final DateTime valueUpdatedAt;

  final DateTime? startDate;
  final DateTime? maturityDate;

  /// Annual percentage, e.g. 7.1.
  final double? interestRate;
  final double? installmentAmount;
  final double? quantityGrams;
  final double? emi;
  final bool remind;
  final OwnerTag? owner;
  final PurposeTag? purpose;

  EntryType get type => category.type;

  bool get isAsset => type == EntryType.asset;

  /// Manual-mode convenience getters. Screens that must respect weight/accrual
  /// modes use `effectiveGain` / `effectiveGainPercent` from effective_value.dart.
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
    ValueMode? valueMode,
    DateTime? valueUpdatedAt,
    Object? startDate = _unset,
    Object? maturityDate = _unset,
    Object? interestRate = _unset,
    Object? installmentAmount = _unset,
    Object? quantityGrams = _unset,
    Object? emi = _unset,
    bool? remind,
    Object? owner = _unset,
    Object? purpose = _unset,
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
      valueMode: valueMode ?? this.valueMode,
      valueUpdatedAt: valueUpdatedAt ?? this.valueUpdatedAt,
      startDate: identical(startDate, _unset)
          ? this.startDate
          : startDate as DateTime?,
      maturityDate: identical(maturityDate, _unset)
          ? this.maturityDate
          : maturityDate as DateTime?,
      interestRate: identical(interestRate, _unset)
          ? this.interestRate
          : interestRate as double?,
      installmentAmount: identical(installmentAmount, _unset)
          ? this.installmentAmount
          : installmentAmount as double?,
      quantityGrams: identical(quantityGrams, _unset)
          ? this.quantityGrams
          : quantityGrams as double?,
      emi: identical(emi, _unset) ? this.emi : emi as double?,
      remind: remind ?? this.remind,
      owner: identical(owner, _unset) ? this.owner : owner as OwnerTag?,
      purpose: identical(purpose, _unset)
          ? this.purpose
          : purpose as PurposeTag?,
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
      'value_mode': valueMode.id,
      'value_updated_at': valueUpdatedAt.millisecondsSinceEpoch,
      'start_date': startDate == null ? null : dateKey(startDate!),
      'maturity_date': maturityDate == null ? null : dateKey(maturityDate!),
      'interest_rate': interestRate,
      'installment_amount': installmentAmount,
      'quantity_grams': quantityGrams,
      'emi': emi,
      'remind': remind ? 1 : 0,
      'owner': owner?.name,
      'purpose': purpose?.name,
    };
  }

  factory Entry.fromMap(Map<String, Object?> map) {
    final updatedAt = DateTime.fromMillisecondsSinceEpoch(
      map['updated_at']! as int,
    );
    final confirmedAtMillis = map['value_updated_at'] as int?;

    return Entry(
      id: map['id']! as String,
      name: map['name']! as String,
      category: Category.fromId(map['category']! as String),
      currentValue: (map['current_value']! as num).toDouble(),
      investedAmount: (map['invested_amount'] as num?)?.toDouble(),
      notes: map['notes'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at']! as int),
      updatedAt: updatedAt,
      valueMode: ValueMode.fromId(map['value_mode']),
      valueUpdatedAt: confirmedAtMillis == null
          ? updatedAt
          : DateTime.fromMillisecondsSinceEpoch(confirmedAtMillis),
      startDate: parseDateKey(map['start_date']),
      maturityDate: parseDateKey(map['maturity_date']),
      interestRate: (map['interest_rate'] as num?)?.toDouble(),
      installmentAmount: (map['installment_amount'] as num?)?.toDouble(),
      quantityGrams: (map['quantity_grams'] as num?)?.toDouble(),
      emi: (map['emi'] as num?)?.toDouble(),
      remind: map['remind'] == 1 || map['remind'] == true,
      owner: OwnerTag.fromId(map['owner']),
      purpose: PurposeTag.fromId(map['purpose']),
    );
  }
}
