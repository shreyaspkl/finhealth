import 'package:finhealth/core/categories.dart';
import 'package:finhealth/domain/entry.dart';
import 'package:finhealth/domain/metal_rate.dart';
import 'package:finhealth/domain/returns.dart';
import 'package:flutter_test/flutter_test.dart';

Entry asset({
  required double value,
  required double invested,
  required DateTime start,
}) {
  return Entry(
    id: 'a',
    name: 'Test',
    category: Category.mutualFunds,
    currentValue: value,
    investedAmount: invested,
    startDate: start,
    createdAt: start,
    updatedAt: start,
  );
}

void main() {
  test('CAGR of 1,00,000 to 1,21,000 over exactly two years is 10%', () {
    final rate = cagr(
      invested: 100000,
      current: 121000,
      start: DateTime(2025, 1, 1),
      end: DateTime(2027, 1, 1),
    );
    expect(rate, closeTo(0.10, 0.0001));
  });

  test('CAGR is null for holdings under one year', () {
    expect(
      cagr(
        invested: 100000,
        current: 110000,
        start: DateTime(2026, 1, 1),
        end: DateTime(2026, 6, 1),
      ),
      isNull,
    );
  });

  test('XIRR matches the standard spreadsheet vector', () {
    final rate = xirr([
      CashFlow(date: DateTime(2008, 1, 1), amount: -10000),
      CashFlow(date: DateTime(2008, 3, 1), amount: 2750),
      CashFlow(date: DateTime(2008, 10, 30), amount: 4250),
      CashFlow(date: DateTime(2009, 2, 15), amount: 3250),
      CashFlow(date: DateTime(2009, 4, 1), amount: 2750),
    ]);
    expect(rate, isNotNull);
    expect(rate!, closeTo(0.373362535, 0.000001));
  });

  test('XIRR returns null without a sign change', () {
    expect(
      xirr([
        CashFlow(date: DateTime(2026, 1, 1), amount: -1000),
        CashFlow(date: DateTime(2026, 6, 1), amount: -500),
      ]),
      isNull,
    );
  });

  test('portfolio XIRR includes eligible holdings and reports counts', () {
    final result = portfolioXirr(
      entries: [
        asset(value: 121000, invested: 100000, start: DateTime(2025, 1, 1)),
      ],
      rates: const <MetalRate>[],
      today: DateTime(2027, 1, 1),
    );
    expect(result.used, 1);
    expect(result.total, 1);
    expect(result.rate, closeTo(0.10, 0.001));
  });

  test('portfolio XIRR refuses to annualise a short history', () {
    final result = portfolioXirr(
      entries: [
        asset(value: 110000, invested: 100000, start: DateTime(2026, 1, 1)),
      ],
      rates: const <MetalRate>[],
      today: DateTime(2026, 7, 1),
    );
    expect(result.rate, isNull);
    expect(result.tooShort, isTrue);
    expect(result.used, 1);
  });
}
