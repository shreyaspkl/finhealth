import 'package:finhealth/core/categories.dart';
import 'package:finhealth/domain/entry.dart';
import 'package:finhealth/domain/health_score.dart';
import 'package:finhealth/domain/metal_rate.dart';
import 'package:finhealth/domain/staleness.dart';
import 'package:finhealth/domain/tags.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 11, 15);

Entry e(
  Category category,
  double value, {
  PurposeTag? purpose,
  DateTime? valueUpdatedAt,
}) {
  return Entry(
    id: '${category.name}-$value-${purpose?.name}',
    name: category.label,
    category: category,
    currentValue: value,
    purpose: purpose,
    valueUpdatedAt: valueUpdatedAt ?? DateTime(2026, 11, 1),
    createdAt: DateTime(2025),
    updatedAt: DateTime(2026, 11, 1),
  );
}

void main() {
  test('full emergency, no debt and diversified = 100', () {
    final score = calculateHealthScore(
      entries: [
        e(Category.savingsAccount, 600000),
        e(Category.fixedDeposit, 200000),
        e(Category.mutualFunds, 200000),
        e(Category.gold, 200000),
        e(Category.crypto, 200000),
      ],
      rates: const <MetalRate>[],
      monthlyExpenses: 100000,
      today: today,
    );
    expect(score.emergencyMonths, 6);
    expect(score.debtToAsset, 0);
    expect(score.score, 100);
    expect(score.band, HealthBand.healthy);
  });

  test('three months of emergency fund scores 80', () {
    final score = calculateHealthScore(
      entries: [
        e(Category.savingsAccount, 300000),
        e(Category.fixedDeposit, 200000),
        e(Category.mutualFunds, 200000),
        e(Category.gold, 200000),
        e(Category.crypto, 200000),
      ],
      rates: const <MetalRate>[],
      monthlyExpenses: 100000,
      today: today,
    );
    expect(score.emergencyMonths, 3);
    expect(score.score, 80);
    expect(score.band, HealthBand.healthy);
  });

  test('missing monthly expenses drops and rescales the component', () {
    final score = calculateHealthScore(
      entries: [
        e(Category.savingsAccount, 300000),
        e(Category.fixedDeposit, 200000),
        e(Category.mutualFunds, 200000),
        e(Category.gold, 200000),
        e(Category.crypto, 200000),
      ],
      rates: const <MetalRate>[],
      monthlyExpenses: null,
      today: today,
    );
    expect(score.emergencyMonths, isNull);
    expect(score.score, 100);
  });

  test('40% debt-to-assets scores 75 without expenses', () {
    final score = calculateHealthScore(
      entries: [
        e(Category.savingsAccount, 200000),
        e(Category.fixedDeposit, 200000),
        e(Category.mutualFunds, 200000),
        e(Category.gold, 200000),
        e(Category.crypto, 200000),
        e(Category.personalLoan, 400000),
      ],
      rates: const <MetalRate>[],
      monthlyExpenses: null,
      today: today,
    );
    expect(score.debtToAsset, closeTo(0.4, 0.0001));
    expect(score.score, 75);
    expect(score.band, HealthBand.fair);
  });

  test('90% concentration gives zero diversification marks', () {
    final score = calculateHealthScore(
      entries: [
        e(Category.fixedDeposit, 900000),
        e(Category.savingsAccount, 100000),
      ],
      rates: const <MetalRate>[],
      monthlyExpenses: null,
      today: today,
    );
    expect(score.largestGroupShare, closeTo(0.9, 0.0001));
    expect(score.score, 50);
    expect(score.band, HealthBand.needsAttention);
  });

  test('70% concentration gives half diversification marks', () {
    final score = calculateHealthScore(
      entries: [
        e(Category.fixedDeposit, 700000),
        e(Category.savingsAccount, 300000),
      ],
      rates: const <MetalRate>[],
      monthlyExpenses: null,
      today: today,
    );
    expect(score.score, 75);
  });

  test('tips are capped at three and prioritise expensive debt', () {
    final score = calculateHealthScore(
      entries: [
        e(
          Category.savingsAccount,
          100000,
          valueUpdatedAt: DateTime(2026, 9, 1),
        ),
        e(Category.creditCard, 200000),
      ],
      rates: const <MetalRate>[],
      monthlyExpenses: null,
      today: today,
    );
    expect(score.tips, hasLength(3));
    expect(score.tips.first.toLowerCase(), contains('credit card'));
    expect(score.tips.any((tip) => tip.contains('60%')), isTrue);
  });

  test('emergency-tagged entries count towards liquid funds once', () {
    final score = calculateHealthScore(
      entries: [
        e(Category.mutualFunds, 200000, purpose: PurposeTag.emergency),
        e(Category.savingsAccount, 100000),
        e(Category.fixedDeposit, 200000),
      ],
      rates: const <MetalRate>[],
      monthlyExpenses: 100000,
      today: today,
    );
    expect(score.emergencyMonths, 3);
  });

  test('accrual entries are never stale; old manual entries are', () {
    final manual = e(
      Category.savingsAccount,
      100000,
      valueUpdatedAt: DateTime(2026, 9, 1),
    );
    final accrual = Entry(
      id: 'fd',
      name: 'FD',
      category: Category.fixedDeposit,
      currentValue: 100000,
      valueMode: ValueMode.accrual,
      valueUpdatedAt: DateTime(2026, 1, 1),
      createdAt: DateTime(2025),
      updatedAt: DateTime(2025),
    );
    expect(staleInfoFor(manual, const [], today: today).isStale, isTrue);
    expect(staleInfoFor(accrual, const [], today: today).isStale, isFalse);
    expect(staleCount([manual, accrual], const [], today: today), 1);
  });
}
