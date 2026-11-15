import 'package:finhealth/core/categories.dart';
import 'package:finhealth/domain/entry.dart';
import 'package:finhealth/domain/net_worth_summary.dart';
import 'package:flutter_test/flutter_test.dart';

Entry entry({
  required Category category,
  required double value,
  double? invested,
}) {
  final now = DateTime(2026, 1, 1);
  return Entry(
    id: '${category.name}-$value',
    name: category.label,
    category: category,
    currentValue: value,
    investedAmount: invested,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('NetWorthSummary', () {
    test('starts empty', () {
      const summary = NetWorthSummary.empty();
      expect(summary.netWorth, 0);
      expect(summary.gain, isNull);
      expect(summary.gainPercent, isNull);
    });

    test('subtracts liabilities from assets', () {
      final summary = NetWorthSummary.fromEntries([
        entry(category: Category.savingsAccount, value: 1000),
        entry(category: Category.mutualFunds, value: 500),
        entry(category: Category.homeLoan, value: 400),
      ]);
      expect(summary.totalAssets, 1500);
      expect(summary.totalLiabilities, 400);
      expect(summary.netWorth, 1100);
    });

    test('only counts invested amounts on assets', () {
      final summary = NetWorthSummary.fromEntries([
        entry(category: Category.mutualFunds, value: 1100, invested: 1000),
        entry(category: Category.savingsAccount, value: 500),
        entry(category: Category.creditCard, value: 200, invested: 999),
      ]);
      expect(summary.totalInvested, 1000);
      expect(summary.investedCurrentValue, 1100);
      expect(summary.gain, 100);
      expect(summary.gainPercent, closeTo(0.1, 0.000001));
    });

    test('reports a loss as a negative gain', () {
      final summary = NetWorthSummary.fromEntries([
        entry(category: Category.stocks, value: 800, invested: 1000),
      ]);
      expect(summary.gain, -200);
      expect(summary.gainPercent, closeTo(-0.2, 0.000001));
    });

    test('leaves gain null when no asset has an invested amount', () {
      final summary = NetWorthSummary.fromEntries([
        entry(category: Category.gold, value: 800),
      ]);
      expect(summary.gain, isNull);
      expect(summary.gainPercent, isNull);
    });
  });

  group('allocationByGroup', () {
    test('groups assets, ignores liabilities, and sorts by amount', () {
      final slices = allocationByGroup([
        entry(category: Category.savingsAccount, value: 100),
        entry(category: Category.fixedDeposit, value: 300),
        entry(category: Category.homeLoan, value: 9000),
        entry(category: Category.mutualFunds, value: 600),
      ]);

      expect(slices.map((slice) => slice.group), [
        CategoryGroup.marketLinked,
        CategoryGroup.fixedIncome,
        CategoryGroup.cashAndBank,
      ]);
      expect(slices[0].amount, 600);
      expect(slices[0].share, closeTo(0.6, 0.000001));
      expect(slices[1].share, closeTo(0.3, 0.000001));
      expect(slices[2].share, closeTo(0.1, 0.000001));
    });

    test('sums categories that share a group', () {
      final slices = allocationByGroup([
        entry(category: Category.savingsAccount, value: 100),
        entry(category: Category.cashInHand, value: 200),
      ]);
      expect(slices, hasLength(1));
      expect(slices.single.amount, 300);
      expect(slices.single.share, 1);
    });

    test('is empty when there are no assets', () {
      expect(
        allocationByGroup([entry(category: Category.homeLoan, value: 5000)]),
        isEmpty,
      );
    });
  });
}
