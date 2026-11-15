import 'package:finhealth/core/categories.dart';
import 'package:finhealth/domain/allocation.dart';
import 'package:finhealth/domain/entry.dart';
import 'package:finhealth/domain/metal_rate.dart';
import 'package:flutter_test/flutter_test.dart';

Entry e(Category category, double value) {
  return Entry(
    id: '${category.name}-$value',
    name: category.label,
    category: category,
    currentValue: value,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
}

void main() {
  test('actual, target and drift are calculated in percentage points', () {
    final result = compareAllocation(
      entries: [
        e(Category.savingsAccount, 100),
        e(Category.fixedDeposit, 300),
        e(Category.mutualFunds, 600),
        e(Category.plot, 1000),
      ],
      rates: const <MetalRate>[],
      targets: const {'cashAndBank': 10, 'fixedIncome': 20, 'marketLinked': 70},
      excludeRealAssets: true,
    );

    expect(result, isNotNull);
    expect(result!.investableTotal, 1000);
    final cash = result.rows.firstWhere(
      (row) => row.group == CategoryGroup.cashAndBank,
    );
    final debt = result.rows.firstWhere(
      (row) => row.group == CategoryGroup.fixedIncome,
    );
    final equity = result.rows.firstWhere(
      (row) => row.group == CategoryGroup.marketLinked,
    );
    expect(cash.actualPercent, 10);
    expect(cash.driftPp, 0);
    expect(debt.actualPercent, 30);
    expect(debt.driftPp, 10);
    expect(debt.amountToMove, 100);
    expect(equity.actualPercent, 60);
    expect(equity.driftPp, -10);
    expect(equity.amountToMove, -100);
    expect(debt.isDrifting, isTrue);
  });

  test('real assets can be included or excluded', () {
    final entries = [e(Category.savingsAccount, 100), e(Category.plot, 900)];
    final excluded = compareAllocation(
      entries: entries,
      rates: const [],
      targets: const {'cashAndBank': 100},
      excludeRealAssets: true,
    );
    expect(excluded!.investableTotal, 100);
    expect(
      excluded.rows
          .firstWhere((row) => row.group == CategoryGroup.cashAndBank)
          .actualPercent,
      100,
    );

    final included = compareAllocation(
      entries: entries,
      rates: const [],
      targets: const {'cashAndBank': 10, 'realAssets': 90},
      excludeRealAssets: false,
    );
    expect(included!.investableTotal, 1000);
  });

  test('no targets returns null', () {
    expect(
      compareAllocation(
        entries: [e(Category.savingsAccount, 100)],
        rates: const [],
        targets: const {},
        excludeRealAssets: true,
      ),
      isNull,
    );
  });

  test('targets total helper validates sums', () {
    expect(targetsTotal({'a': 60, 'b': 30, 'c': 10}), 100);
  });
}
