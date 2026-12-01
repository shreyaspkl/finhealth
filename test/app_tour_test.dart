import 'package:finhealth/core/theme.dart';
import 'package:finhealth/features/onboarding/app_tour_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget harness(VoidCallback onDone) {
    return MaterialApp(
      theme: AppTheme.light,
      home: AppTourScreen(onDone: onDone),
    );
  }

  testWidgets('walks through every page and finishes', (tester) async {
    var done = 0;
    await tester.pumpWidget(harness(() => done++));

    expect(find.text('Welcome to FinHealth'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Home is your overview'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Budget the month'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Track who owes whom'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Holdings holds the detail'), findsOneWidget);
    expect(find.text('Start using FinHealth'), findsOneWidget);

    await tester.tap(find.text('Start using FinHealth'));
    expect(done, 1);
  });

  testWidgets('skip finishes immediately', (tester) async {
    var done = 0;
    await tester.pumpWidget(harness(() => done++));
    await tester.tap(find.text('Skip'));
    expect(done, 1);
  });
}
