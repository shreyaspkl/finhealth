import 'package:finhealth/core/theme.dart';
import 'package:finhealth/domain/budget.dart';
import 'package:finhealth/features/budget/budget_screen.dart';
import 'package:finhealth/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeBudgetNotifier extends BudgetNotifier {
  _FakeBudgetNotifier(this.data);

  final BudgetData data;

  @override
  Future<BudgetData> build() async => data;
}

BudgetMonth month(double salary) {
  return BudgetMonth(
    month: '2026-11',
    salary: salary,
    createdAt: DateTime(2026, 11, 1),
    updatedAt: DateTime(2026, 11, 1),
  );
}

BudgetItem item({
  required String id,
  required String label,
  required double amount,
  BudgetKind kind = BudgetKind.spent,
}) {
  return BudgetItem(
    id: id,
    month: '2026-11',
    kind: kind,
    label: label,
    amount: amount,
    createdAt: DateTime(2026, 11, 1),
  );
}

void main() {
  Widget harness(BudgetData data) {
    return ProviderScope(
      overrides: [budgetProvider.overrideWith(() => _FakeBudgetNotifier(data))],
      child: MaterialApp(theme: AppTheme.light, home: const BudgetScreen()),
    );
  }

  testWidgets('empty month asks for a salary and shows both sections', (
    tester,
  ) async {
    await tester.pumpWidget(harness(const BudgetData()));
    await tester.pumpAndSettle();

    expect(find.text('Budget'), findsOneWidget);
    expect(find.text('Salary'), findsWidgets);
    expect(find.text('Set your salary'), findsOneWidget);
    expect(find.text('Spent'), findsWidgets);
    expect(find.text('Planned'), findsWidgets);
    expect(
      find.text('Nothing spent yet. Add what you spent this month.'),
      findsOneWidget,
    );
  });

  testWidgets('shows rows, totals and the remaining amount', (tester) async {
    final data = BudgetData(
      month: month(85000),
      items: [
        item(id: '1', label: 'Groceries', amount: 6200),
        item(
          id: '2',
          label: 'House rent',
          amount: 18000,
          kind: BudgetKind.planned,
        ),
      ],
    );

    await tester.pumpWidget(harness(data));
    await tester.pumpAndSettle();

    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('House rent'), findsOneWidget);
    expect(find.text('₹6,200'), findsWidgets);
    expect(find.text('₹18,000'), findsWidgets);
    expect(find.text('₹60,800'), findsOneWidget);
    expect(find.text('Left'), findsOneWidget);
  });

  testWidgets('over-committed month is labelled as over budget', (
    tester,
  ) async {
    final data = BudgetData(
      month: month(5000),
      items: [item(id: '1', label: 'Groceries', amount: 7000)],
    );

    await tester.pumpWidget(harness(data));
    await tester.pumpAndSettle();

    expect(find.text('Over by'), findsOneWidget);
    expect(find.text('₹2,000'), findsWidgets);
  });

  testWidgets('Add opens the row sheet with description and amount', (
    tester,
  ) async {
    await tester.pumpWidget(harness(BudgetData(month: month(85000))));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Add').first);
    await tester.pumpAndSettle();

    expect(find.text('Add budget row'), findsOneWidget);
    expect(find.text('What was it for?'), findsOneWidget);
    expect(find.text('Amount'), findsOneWidget);
    expect(find.text('Save row'), findsOneWidget);
  });

  testWidgets('row sheet keeps the text field above an open keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 1992); // 390 x 664 logical
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(harness(BudgetData(month: month(85000))));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Add').first);
    await tester.pumpAndSettle();

    // Simulate the on-screen keyboard covering the bottom 300 logical pixels.
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await tester.pumpAndSettle();

    const keyboardTop = 664.0 - 300.0;
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      final rect = tester.getRect(fields.at(i));
      expect(
        rect.top,
        greaterThanOrEqualTo(0),
        reason: 'field $i must not be pushed above the screen',
      );
      expect(
        rect.bottom,
        lessThanOrEqualTo(keyboardTop + 1),
        reason: 'field $i must stay clear of the keyboard',
      );
    }
    expect(find.text('Save row'), findsOneWidget);
  });
}
