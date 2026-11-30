import '../core/formatters.dart';

/// A budget line is either money already spent or money still planned.
enum BudgetKind {
  spent('spent', 'Spent'),
  planned('planned', 'Planned');

  const BudgetKind(this.id, this.label);

  final String id;
  final String label;

  static BudgetKind fromId(Object? id) {
    for (final kind in values) {
      if (kind.id == id) return kind;
    }
    return BudgetKind.spent;
  }
}

/// `YYYY-MM` key for a month. Budget data is always addressed by month.
String budgetMonthKey(DateTime month) {
  final padded = month.month.toString().padLeft(2, '0');
  return '${month.year}-$padded';
}

DateTime budgetMonthFromKey(String key) {
  final parts = key.split('-');
  return DateTime(int.parse(parts[0]), int.parse(parts[1]));
}

String budgetMonthLabel(DateTime month) => '${monthLabel(month)} ${month.year}';

/// First day of the month, used everywhere to avoid day drift.
DateTime normalizeBudgetMonth(DateTime date) => DateTime(date.year, date.month);

class BudgetMonth {
  const BudgetMonth({
    required this.month,
    required this.salary,
    required this.createdAt,
    required this.updatedAt,
  });

  final String month;
  final double salary;
  final DateTime createdAt;
  final DateTime updatedAt;

  BudgetMonth copyWith({double? salary, DateTime? updatedAt}) {
    return BudgetMonth(
      month: month,
      salary: salary ?? this.salary,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'month': month,
      'salary': salary,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  static BudgetMonth fromMap(Map<String, Object?> map) {
    return BudgetMonth(
      month: map['month']! as String,
      salary: (map['salary'] as num?)?.toDouble() ?? 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as num?)?.toInt() ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}

class BudgetItem {
  const BudgetItem({
    required this.id,
    required this.month,
    required this.kind,
    required this.label,
    required this.amount,
    required this.createdAt,
    this.sortOrder = 0,
  });

  final String id;
  final String month;
  final BudgetKind kind;
  final String label;
  final double amount;
  final DateTime createdAt;
  final int sortOrder;

  BudgetItem copyWith({
    BudgetKind? kind,
    String? label,
    double? amount,
    int? sortOrder,
  }) {
    return BudgetItem(
      id: id,
      month: month,
      kind: kind ?? this.kind,
      label: label ?? this.label,
      amount: amount ?? this.amount,
      createdAt: createdAt,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'month': month,
      'kind': kind.id,
      'label': label,
      'amount': amount,
      'created_at': createdAt.millisecondsSinceEpoch,
      'sort_order': sortOrder,
    };
  }

  static BudgetItem fromMap(Map<String, Object?> map) {
    return BudgetItem(
      id: map['id']! as String,
      month: map['month']! as String,
      kind: BudgetKind.fromId(map['kind']),
      label: (map['label'] as String? ?? '').trim(),
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as num?)?.toInt() ?? 0,
      ),
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One month of budget data plus the derived totals the screen shows.
class BudgetData {
  const BudgetData({this.month, this.items = const []});

  final BudgetMonth? month;
  final List<BudgetItem> items;

  double get salary => month?.salary ?? 0;

  double get spent => items
      .where((item) => item.kind == BudgetKind.spent)
      .fold(0, (sum, item) => sum + item.amount);

  double get planned => items
      .where((item) => item.kind == BudgetKind.planned)
      .fold(0, (sum, item) => sum + item.amount);

  /// Salary minus everything already spent and everything still committed.
  /// Can go negative when the month is over-committed.
  double get left => salary - spent - planned;

  bool get isOverCommitted => left < 0;

  bool get isEmpty => items.isEmpty && salary == 0;

  List<BudgetItem> ofKind(BudgetKind kind) {
    final list = items.where((item) => item.kind == kind).toList();
    list.sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0 ? byOrder : a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }
}
