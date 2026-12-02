import 'package:finhealth/core/theme.dart';
import 'package:finhealth/domain/owed.dart';
import 'package:finhealth/features/owed/owed_screen.dart';
import 'package:finhealth/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// In-memory stand-in so the screen test never touches a real database (sqflite
/// I/O does not complete under the widget test's fake async).
class _FakeOwedNotifier extends OwedNotifier {
  _FakeOwedNotifier(this.items);

  final List<Owed> items;

  @override
  Future<List<Owed>> build() async => items;
}

void main() {
  Widget harness(List<Owed> items) {
    return ProviderScope(
      overrides: [owedProvider.overrideWith(() => _FakeOwedNotifier(items))],
      child: MaterialApp(theme: AppTheme.light, home: const OwedScreen()),
    );
  }

  testWidgets('shows the empty state with an add action', (tester) async {
    await tester.pumpWidget(harness(const []));
    await tester.pumpAndSettle();

    expect(find.text('Owed'), findsOneWidget);
    expect(find.text('Nothing to get yet'), findsOneWidget);
    expect(find.text('Add money to get'), findsOneWidget);
  });

  testWidgets('lists open records grouped by party and totals', (tester) async {
    final items = [
      Owed(
        id: 'a',
        direction: OwedDirection.receivable,
        party: 'Ravi Kumar',
        note: 'Weekend trip',
        amount: 18000,
        paidAmount: 5000,
        createdAt: DateTime(2026, 3, 1),
        dueDate: DateTime.now().add(const Duration(days: 12)),
      ),
      Owed(
        id: 'b',
        direction: OwedDirection.payable,
        party: 'Anil',
        note: 'Sofa repair',
        amount: 9500,
        createdAt: DateTime(2026, 3, 2),
      ),
    ];

    await tester.pumpWidget(harness(items));
    await tester.pumpAndSettle();

    expect(find.text('Ravi Kumar'), findsOneWidget);
    expect(find.text('Weekend trip'), findsOneWidget);
    expect(find.textContaining('₹13,000'), findsWidgets);
    expect(find.text('Due in 12d'), findsOneWidget);

    await tester.tap(find.text('I need to pay').first);
    await tester.pumpAndSettle();
    expect(find.text('Anil'), findsOneWidget);
    expect(find.text('Sofa repair'), findsOneWidget);
    expect(find.text('Ravi Kumar'), findsNothing);
  });

  testWidgets('opens the record form from the FAB', (tester) async {
    await tester.pumpWidget(harness(const []));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('New record'), findsOneWidget);
    expect(find.text('Who will pay you'), findsOneWidget);
  });
}
