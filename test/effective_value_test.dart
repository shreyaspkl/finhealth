import 'package:finhealth/domain/effective_value.dart';
import 'package:finhealth/domain/entry.dart';
import 'package:finhealth/core/categories.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('manual value is returned unchanged', () {
    final entry = Entry(
      id: '1',
      name: 'Cash',
      category: Category.savingsAccount,
      currentValue: 1000,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    expect(effectiveValue(entry, {}), 1000);
  });

  test('weight mode uses grams × rate', () {
    final entry = Entry(
      id: '1',
      name: 'Gold',
      category: Category.gold,
      currentValue: 0,
      quantityGrams: 50,
      valueMode: ValueMode.weight,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    expect(
      effectiveValue(entry, {'gold': 7250}, today: DateTime(2026)),
      362500,
    );
  });

  test('weight mode falls back to the cached value without a rate', () {
    final entry = Entry(
      id: '1',
      name: 'Gold',
      category: Category.gold,
      currentValue: 300000,
      quantityGrams: 50,
      valueMode: ValueMode.weight,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    expect(effectiveValue(entry, {}, today: DateTime(2026)), 300000);
  });

  test('FD accrual matches the quarterly vector', () {
    final entry = Entry(
      id: '1',
      name: 'FD',
      category: Category.fixedDeposit,
      currentValue: 100000,
      investedAmount: 100000,
      valueMode: ValueMode.accrual,
      startDate: DateTime(2025, 1, 1),
      maturityDate: DateTime(2026, 1, 1),
      interestRate: 7,
      createdAt: DateTime(2025),
      updatedAt: DateTime(2025),
    );
    expect(
      effectiveValue(entry, {}, today: DateTime(2026, 1, 1)),
      closeTo(107185.90, 1),
    );
    expect(effectiveInvested(entry), 100000);
  });

  test('RD accrual uses paid instalments and grows invested amount', () {
    final entry = Entry(
      id: '1',
      name: 'RD',
      category: Category.recurringDeposit,
      currentValue: 0,
      valueMode: ValueMode.accrual,
      startDate: DateTime(2025, 1, 15),
      maturityDate: DateTime(2026, 1, 15),
      interestRate: 7,
      installmentAmount: 5000,
      createdAt: DateTime(2025),
      updatedAt: DateTime(2025),
    );
    expect(
      effectiveValue(entry, {}, today: DateTime(2025, 7, 15)),
      closeTo(35611.21, 1),
    );
    expect(effectiveInvested(entry, today: DateTime(2025, 7, 15)), 35000);
  });
}
