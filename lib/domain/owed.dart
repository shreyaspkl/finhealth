import '../core/dates.dart';

/// Which way the money moves. `receivable` = someone owes me,
/// `payable` = I owe someone.
enum OwedDirection {
  receivable('receivable', 'I will get'),
  payable('payable', 'I need to pay');

  const OwedDirection(this.id, this.label);

  final String id;
  final String label;

  static OwedDirection fromId(Object? id) {
    for (final direction in values) {
      if (direction.id == id) return direction;
    }
    return OwedDirection.receivable;
  }
}

enum OwedStatus {
  open('open', 'Open'),
  settled('settled', 'Settled');

  const OwedStatus(this.id, this.label);

  final String id;
  final String label;

  static OwedStatus fromId(Object? id) {
    for (final status in values) {
      if (status.id == id) return status;
    }
    return OwedStatus.open;
  }
}

/// One lending/borrowing record. This is a separate ledger: it never feeds the
/// net worth calculation, snapshots or allocation.
class Owed {
  Owed({
    required this.id,
    required this.direction,
    required this.party,
    this.note,
    required this.amount,
    this.paidAmount = 0,
    this.status = OwedStatus.open,
    required this.createdAt,
    this.dueDate,
    this.settledAt,
  });

  final String id;
  final OwedDirection direction;
  final String party;
  final String? note;
  final double amount;
  final double paidAmount;
  final OwedStatus status;
  final DateTime createdAt;
  final DateTime? dueDate;
  final DateTime? settledAt;

  /// What is still outstanding. Never negative, because a payment above the
  /// agreed amount should not flip into money owed the other way.
  double get balance {
    final remaining = amount - paidAmount;
    return remaining <= 0 ? 0 : remaining;
  }

  bool get isSettled => status == OwedStatus.settled || balance <= 0;

  bool get isReceivable => direction == OwedDirection.receivable;

  /// Positive = due in the future, 0 = today, negative = overdue.
  int? daysUntilDue(DateTime today) {
    final due = dueDate;
    if (due == null) return null;
    return daysBetween(today, due);
  }

  bool isOverdue(DateTime today) {
    if (isSettled) return false;
    final days = daysUntilDue(today);
    return days != null && days < 0;
  }

  Owed copyWith({
    OwedDirection? direction,
    String? party,
    Object? note = _unset,
    double? amount,
    double? paidAmount,
    OwedStatus? status,
    Object? dueDate = _unset,
    Object? settledAt = _unset,
  }) {
    return Owed(
      id: id,
      direction: direction ?? this.direction,
      party: party ?? this.party,
      note: identical(note, _unset) ? this.note : note as String?,
      amount: amount ?? this.amount,
      paidAmount: paidAmount ?? this.paidAmount,
      status: status ?? this.status,
      createdAt: createdAt,
      dueDate: identical(dueDate, _unset) ? this.dueDate : dueDate as DateTime?,
      settledAt: identical(settledAt, _unset)
          ? this.settledAt
          : settledAt as DateTime?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'direction': direction.id,
      'party': party,
      'note': note,
      'amount': amount,
      'paid_amount': paidAmount,
      'status': status.id,
      'created_at': createdAt.millisecondsSinceEpoch,
      'due_date': dueDate == null ? null : dateKey(dueDate!),
      'settled_at': settledAt?.millisecondsSinceEpoch,
    };
  }

  static Owed fromMap(Map<String, Object?> map) {
    final settledMillis = map['settled_at'];
    return Owed(
      id: map['id']! as String,
      direction: OwedDirection.fromId(map['direction']),
      party: (map['party'] as String? ?? '').trim(),
      note: (map['note'] as String?)?.trim().isEmpty ?? true
          ? null
          : (map['note'] as String).trim(),
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      paidAmount: (map['paid_amount'] as num?)?.toDouble() ?? 0,
      status: OwedStatus.fromId(map['status']),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as num?)?.toInt() ?? 0,
      ),
      dueDate: parseDateKey(map['due_date']),
      settledAt: settledMillis is num
          ? DateTime.fromMillisecondsSinceEpoch(settledMillis.toInt())
          : null,
    );
  }
}

/// Totals for the two directions, counting only what is still outstanding.
class OwedTotals {
  const OwedTotals({this.receivable = 0, this.payable = 0, this.settled = 0});

  final double receivable;
  final double payable;
  final int settled;

  /// Positive means more people owe you than you owe.
  double get net => receivable - payable;

  bool get isEmpty => receivable == 0 && payable == 0 && settled == 0;

  factory OwedTotals.from(Iterable<Owed> items) {
    var receivable = 0.0;
    var payable = 0.0;
    var settled = 0;
    for (final item in items) {
      if (item.isSettled) {
        settled++;
        continue;
      }
      if (item.isReceivable) {
        receivable += item.balance;
      } else {
        payable += item.balance;
      }
    }
    return OwedTotals(
      receivable: receivable,
      payable: payable,
      settled: settled,
    );
  }
}

/// One row of the grouped list: a person/company and everything they owe or are
/// owed, in a single direction.
class OwedParty {
  const OwedParty({
    required this.party,
    required this.direction,
    required this.items,
  });

  final String party;
  final OwedDirection direction;
  final List<Owed> items;

  double get total => items.fold(0, (sum, item) => sum + item.balance);

  Owed? get nextDue {
    Owed? next;
    for (final item in items) {
      if (item.isSettled || item.dueDate == null) continue;
      if (next == null || item.dueDate!.isBefore(next.dueDate!)) next = item;
    }
    return next;
  }
}

/// Groups open records by party for one direction, biggest total first.
List<OwedParty> groupOwedByParty(
  Iterable<Owed> items,
  OwedDirection direction,
) {
  final grouped = <String, List<Owed>>{};
  for (final item in items) {
    if (item.isSettled || item.direction != direction) continue;
    final key = item.party.toLowerCase();
    grouped.putIfAbsent(key, () => <Owed>[]).add(item);
  }
  final parties = [
    for (final entry in grouped.entries)
      OwedParty(
        party: entry.value.first.party,
        direction: direction,
        items: entry.value..sort(_byDueThenAmount),
      ),
  ];
  parties.sort((a, b) => b.total.compareTo(a.total));
  return parties;
}

int _byDueThenAmount(Owed a, Owed b) {
  final left = a.dueDate;
  final right = b.dueDate;
  if (left == null && right == null) {
    return b.createdAt.compareTo(a.createdAt);
  }
  if (left == null) return 1;
  if (right == null) return -1;
  final byDate = left.compareTo(right);
  return byDate != 0 ? byDate : b.amount.compareTo(a.amount);
}

const Object _unset = Object();
