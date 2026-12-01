import 'package:finhealth/core/categories.dart';
import 'package:finhealth/core/theme.dart';
import 'package:finhealth/domain/app_settings.dart';
import 'package:finhealth/domain/budget.dart';
import 'package:finhealth/domain/entry.dart';
import 'package:finhealth/domain/metal_rate.dart';
import 'package:finhealth/domain/owed.dart';
import 'package:finhealth/features/home/home_screen.dart';
import 'package:finhealth/state/navigation.dart';
import 'package:finhealth/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeEntries extends EntriesNotifier {
  _FakeEntries(this.items);

  final List<Entry> items;

  @override
  Future<List<Entry>> build() async => items;
}

class _FakeRates extends RatesNotifier {
  @override
  Future<List<MetalRate>> build() async => const [];
}

class _FakeOwed extends OwedNotifier {
  _FakeOwed(this.items);

  final List<Owed> items;

  @override
  Future<List<Owed>> build() async => items;
}

class _FakeSettings extends AppSettingsNotifier {
  _FakeSettings({this.hidden = false});

  final bool hidden;

  @override
  Future<AppSettings> build() async => AppSettings(amountsHidden: hidden);
}

void main() {
  final now = DateTime(2026, 12, 1);

  Entry entry(double value) {
    return Entry(
      id: 'e1',
      name: 'Savings',
      category: Category.savingsAccount,
      currentValue: value,
      createdAt: now,
      updatedAt: now,
    );
  }

  Widget harness({
    List<Owed> owed = const [],
    BudgetData? budget,
    bool hidden = false,
  }) {
    return ProviderScope(
      overrides: [
        entriesProvider.overrideWith(() => _FakeEntries([entry(240000)])),
        ratesProvider.overrideWith(_FakeRates.new),
        appSettingsProvider.overrideWith(() => _FakeSettings(hidden: hidden)),
        owedProvider.overrideWith(() => _FakeOwed(owed)),
        currentMonthBudgetProvider.overrideWith(
          (ref) async => budget ?? const BudgetData(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const HomeScreen()),
    );
  }

  testWidgets('shows overview tiles with the real numbers', (tester) async {
    final owed = [
      Owed(
        id: 'o1',
        direction: OwedDirection.receivable,
        party: 'Ravi',
        amount: 45000,
        paidAmount: 12000,
        createdAt: now,
      ),
      Owed(
        id: 'o2',
        direction: OwedDirection.payable,
        party: 'Anil',
        amount: 12000,
        createdAt: now,
      ),
    ];
    final budget = BudgetData(
      month: BudgetMonth(
        month: '2026-12',
        salary: 85000,
        createdAt: now,
        updatedAt: now,
      ),
      items: [
        BudgetItem(
          id: 'b1',
          month: '2026-12',
          kind: BudgetKind.spent,
          label: 'Groceries',
          amount: 6200,
          createdAt: now,
        ),
        BudgetItem(
          id: 'b2',
          month: '2026-12',
          kind: BudgetKind.planned,
          label: 'Rent',
          amount: 18000,
          createdAt: now,
        ),
      ],
    );

    await tester.pumpWidget(harness(owed: owed, budget: budget));
    await tester.pumpAndSettle();

    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Net worth'), findsOneWidget);
    expect(find.text('₹2,40,000'), findsOneWidget);
    expect(find.text('Owed'), findsWidgets);
    expect(find.text('₹21,000'), findsOneWidget);
    expect(find.text('in your favour'), findsOneWidget);
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('₹60,800'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.text('₹6,200'), findsOneWidget);
    expect(find.text('Quick add'), findsOneWidget);
  });

  testWidgets('hides every amount when privacy mode is on', (tester) async {
    await tester.pumpWidget(
      harness(
        hidden: true,
        owed: [
          Owed(
            id: 'o1',
            direction: OwedDirection.receivable,
            party: 'Ravi',
            amount: 45000,
            createdAt: now,
          ),
        ],
        budget: BudgetData(
          month: BudgetMonth(
            month: '2026-12',
            salary: 85000,
            createdAt: now,
            updatedAt: now,
          ),
          items: [
            BudgetItem(
              id: 'b1',
              month: '2026-12',
              kind: BudgetKind.spent,
              label: 'Groceries',
              amount: 6200,
              createdAt: now,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('₹2,40,000'), findsNothing);
    expect(find.text('₹45,000'), findsNothing);
    expect(find.text('₹6,200'), findsNothing);
    expect(find.text('₹••••'), findsWidgets);
    expect(find.text('Assets and liabilities hidden'), findsOneWidget);
  });

  testWidgets('tiles switch to the owning tab', (tester) async {
    final container = ProviderContainer(
      overrides: [
        entriesProvider.overrideWith(() => _FakeEntries([entry(1000)])),
        ratesProvider.overrideWith(_FakeRates.new),
        appSettingsProvider.overrideWith(() => _FakeSettings()),
        owedProvider.overrideWith(() => _FakeOwed(const [])),
        currentMonthBudgetProvider.overrideWith(
          (ref) async => const BudgetData(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('This month'));
    await tester.pumpAndSettle();
    expect(container.read(selectedTabProvider), AppTab.budget);

    await tester.tap(find.text('Holdings'));
    await tester.pumpAndSettle();
    expect(container.read(selectedTabProvider), AppTab.holdings);

    await tester.tap(find.text('Owed').first);
    await tester.pumpAndSettle();
    expect(container.read(selectedTabProvider), AppTab.owed);
  });
}
