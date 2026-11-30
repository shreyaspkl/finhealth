import 'dart:convert';
import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../core/categories.dart';
import '../core/dates.dart';
import '../domain/budget.dart';
import '../domain/effective_value.dart';
import '../domain/entry.dart';
import '../domain/loan.dart';
import '../domain/metal_rate.dart';
import '../domain/net_worth_summary.dart';
import '../domain/owed.dart';
import '../domain/snapshot.dart';
import '../domain/tags.dart';

/// Debug-only fixture that makes every v1.1 feature visible. It replaces all
/// existing data. Never call this from a release build.
abstract final class SampleData {
  static Future<void> load(Database db) async {
    final now = DateTime.now();
    final today = dateOnly(now);
    final rates = _rates(today);
    final rateMap = {for (final rate in rates) rate.metal.id: rate.perGram};
    final entries = _entries(today, rateMap, now);
    final summary = NetWorthSummary.fromEntries(
      entries,
      rates: rateMap,
      today: today,
    );

    await db.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('snapshots');
      await txn.delete('rates');
      await txn.delete('settings');
      await txn.delete('owed');
      await txn.delete('budget_items');
      await txn.delete('budget_months');

      for (final rate in rates) {
        await txn.insert('rates', rate.toMap());
      }
      for (final entry in entries) {
        await txn.insert('entries', entry.toMap());
      }
      for (final snapshot in _buildSnapshots(
        totalAssets: summary.totalAssets,
        totalLiabilities: summary.totalLiabilities,
        today: today,
      )) {
        await txn.insert('snapshots', snapshot.toMap());
      }
      for (final item in _owed(today, now)) {
        await txn.insert('owed', item.toMap());
      }
      final budgetMonth = budgetMonthKey(now);
      await txn.insert(
        'budget_months',
        BudgetMonth(
          month: budgetMonth,
          salary: 85000,
          createdAt: now,
          updatedAt: now,
        ).toMap(),
      );
      for (final item in _budget(budgetMonth, now)) {
        await txn.insert('budget_items', item.toMap());
      }
      for (final setting in _settings().entries) {
        await txn.insert('settings', {
          'key': setting.key,
          'value': jsonEncode(setting.value),
        });
      }
    });
  }

  static List<Owed> _owed(DateTime today, DateTime now) {
    return [
      Owed(
        id: const Uuid().v4(),
        direction: OwedDirection.receivable,
        party: 'Ravi Kumar',
        note: 'Weekend trip, he paid the hotel',
        amount: 18000,
        paidAmount: 5000,
        createdAt: now.subtract(const Duration(days: 26)),
        dueDate: today.add(const Duration(days: 12)),
      ),
      Owed(
        id: const Uuid().v4(),
        direction: OwedDirection.receivable,
        party: 'Sneha (cousin)',
        note: 'Laptop down payment',
        amount: 25000,
        createdAt: now.subtract(const Duration(days: 48)),
        dueDate: today.subtract(const Duration(days: 5)),
      ),
      Owed(
        id: const Uuid().v4(),
        direction: OwedDirection.payable,
        party: 'Anil (carpenter)',
        note: 'Sofa repair',
        amount: 9500,
        createdAt: now.subtract(const Duration(days: 8)),
        dueDate: today.add(const Duration(days: 3)),
      ),
      Owed(
        id: const Uuid().v4(),
        direction: OwedDirection.payable,
        party: 'Office lunch club',
        note: 'June contribution',
        amount: 2400,
        paidAmount: 2400,
        status: OwedStatus.settled,
        createdAt: now.subtract(const Duration(days: 60)),
        settledAt: now.subtract(const Duration(days: 55)),
      ),
    ];
  }

  static List<BudgetItem> _budget(String month, DateTime now) {
    final rows = <(String, BudgetKind, double)>[
      ('Groceries', BudgetKind.spent, 6200),
      ('Petrol', BudgetKind.spent, 1800),
      ('Electricity bill', BudgetKind.spent, 2400),
      ('Eating out', BudgetKind.spent, 3900),
      ('House rent', BudgetKind.planned, 18000),
      ('SIP', BudgetKind.planned, 10000),
      ('Insurance', BudgetKind.planned, 2400),
    ];
    return [
      for (var i = 0; i < rows.length; i++)
        BudgetItem(
          id: const Uuid().v4(),
          month: month,
          kind: rows[i].$2,
          label: rows[i].$1,
          amount: rows[i].$3,
          createdAt: now,
          sortOrder: i,
        ),
    ];
  }

  static List<MetalRate> _rates(DateTime today) {
    return [
      MetalRate(metal: Metal.gold, perGram: 7250, updatedAt: today),
      MetalRate(
        metal: Metal.silver,
        perGram: 95,
        updatedAt: today.subtract(const Duration(days: 45)),
      ),
    ];
  }

  static List<Entry> _entries(
    DateTime today,
    Map<String, double> rates,
    DateTime now,
  ) {
    const uuid = Uuid();
    final createdAt = now.subtract(const Duration(days: 500));
    final staleDate = now.subtract(const Duration(days: 45));
    final fdMaturity = today.add(const Duration(days: 25));
    final fdStart = addMonthsClamped(fdMaturity, -12);
    final rdStart = addMonthsClamped(today, -10);
    final rdMaturity = addMonthsClamped(rdStart, 12);
    final loan = payoffFromMonths(
      principal: 1200000,
      annualRatePercent: 8.5,
      months: 180,
      today: today,
    );

    final entries = <Entry>[
      Entry(
        id: uuid.v4(),
        name: 'HDFC Savings',
        category: Category.savingsAccount,
        currentValue: 240000,
        startDate: DateTime(2020, 4, 1),
        owner: OwnerTag.self,
        purpose: PurposeTag.emergency,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'Cash in hand',
        category: Category.cashInHand,
        currentValue: 15000,
        owner: OwnerTag.joint,
        valueUpdatedAt: staleDate,
        createdAt: createdAt,
        updatedAt: staleDate,
      ),
      Entry(
        id: uuid.v4(),
        name: 'HDFC FD',
        category: Category.fixedDeposit,
        currentValue: 0,
        investedAmount: 500000,
        valueMode: ValueMode.accrual,
        startDate: fdStart,
        maturityDate: fdMaturity,
        interestRate: 7.1,
        remind: true,
        owner: OwnerTag.self,
        purpose: PurposeTag.growth,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'RD — ICICI',
        category: Category.recurringDeposit,
        currentValue: 0,
        valueMode: ValueMode.accrual,
        startDate: rdStart,
        maturityDate: rdMaturity,
        interestRate: 6.8,
        installmentAmount: 10000,
        remind: true,
        owner: OwnerTag.spouse,
        purpose: PurposeTag.goal,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'PPF — SBI',
        category: Category.ppf,
        currentValue: 310000,
        investedAmount: 240000,
        startDate: DateTime(2020, 4, 1),
        maturityDate: DateTime(2035, 4, 1),
        interestRate: 7.1,
        remind: true,
        owner: OwnerTag.self,
        purpose: PurposeTag.retirement,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'EPF',
        category: Category.epf,
        currentValue: 700000,
        startDate: DateTime(2015, 4, 1),
        valueUpdatedAt: staleDate,
        owner: OwnerTag.self,
        purpose: PurposeTag.retirement,
        createdAt: createdAt,
        updatedAt: staleDate,
      ),
      Entry(
        id: uuid.v4(),
        name: 'Nifty 50 Index Fund',
        category: Category.mutualFunds,
        currentValue: 680000,
        investedAmount: 550000,
        startDate: DateTime(2023, 6, 1),
        owner: OwnerTag.self,
        purpose: PurposeTag.growth,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'Zerodha Holdings',
        category: Category.stocks,
        currentValue: 220000,
        investedAmount: 250000,
        startDate: DateTime(2026, 6, 1),
        owner: OwnerTag.self,
        purpose: PurposeTag.growth,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'Gold — 50 g',
        category: Category.gold,
        currentValue: 0,
        investedAmount: 300000,
        valueMode: ValueMode.weight,
        quantityGrams: 50,
        startDate: DateTime(2022, 10, 1),
        owner: OwnerTag.spouse,
        purpose: PurposeTag.other,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'Silver — 500 g',
        category: Category.silver,
        currentValue: 0,
        investedAmount: 45000,
        valueMode: ValueMode.weight,
        quantityGrams: 500,
        startDate: DateTime(2024, 1, 1),
        owner: OwnerTag.family,
        purpose: PurposeTag.other,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'CoinDCX portfolio',
        category: Category.crypto,
        currentValue: 45000,
        investedAmount: 30000,
        startDate: DateTime(2024, 11, 1),
        owner: OwnerTag.self,
        purpose: PurposeTag.growth,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'Plot — Kanakapura',
        category: Category.plot,
        currentValue: 1800000,
        startDate: DateTime(2018, 1, 1),
        owner: OwnerTag.joint,
        purpose: PurposeTag.goal,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'Home loan — HDFC',
        category: Category.homeLoan,
        currentValue: 1200000,
        interestRate: 8.5,
        emi: loan?.emi,
        maturityDate: loan?.payoffDate,
        owner: OwnerTag.self,
        createdAt: createdAt,
        updatedAt: now,
      ),
      Entry(
        id: uuid.v4(),
        name: 'HDFC credit card',
        category: Category.creditCard,
        currentValue: 35000,
        owner: OwnerTag.self,
        createdAt: createdAt,
        updatedAt: now,
      ),
    ];

    return [
      for (final entry in entries)
        if (entry.valueMode != ValueMode.manual)
          entry.copyWith(
            currentValue: effectiveValue(entry, rates, today: today),
          )
        else
          entry,
    ];
  }

  static List<Snapshot> _buildSnapshots({
    required double totalAssets,
    required double totalLiabilities,
    required DateTime today,
  }) {
    final snapshots = <Snapshot>[];
    for (var monthsAgo = 12; monthsAgo >= 1; monthsAgo--) {
      final progress = 1 - monthsAgo / 13;
      final factor =
          0.80 + (0.20 * progress) + (math.sin(monthsAgo * 0.9) * 0.006);
      final assets = _round2(totalAssets * factor);
      final liabilities = _round2(
        totalLiabilities * (1 + 0.03 * (1 - progress)),
      );
      snapshots.add(
        Snapshot.fromTotals(
          date: addMonthsClamped(today, -monthsAgo),
          totalAssets: assets,
          totalLiabilities: liabilities,
        ),
      );
    }
    snapshots.add(
      Snapshot.fromTotals(
        date: today,
        totalAssets: totalAssets,
        totalLiabilities: totalLiabilities,
      ),
    );
    return snapshots;
  }

  static Map<String, Object?> _settings() {
    return {
      'allocation_targets': {
        'cashAndBank': 10.0,
        'fixedIncome': 25.0,
        'marketLinked': 45.0,
        'preciousMetals': 15.0,
        'crypto': 5.0,
        'realAssets': 0.0,
      },
      'exclude_real_assets_from_allocation': true,
      'monthly_expenses': 85000.0,
      'amounts_hidden': false,
      'notifications_enabled': true,
    };
  }

  static double _round2(double value) => (value * 100).round() / 100;
}
