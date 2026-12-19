import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tindify/app/app.dart';
import 'package:tindify/app/providers.dart';
import 'package:tindify/app/router/app_router.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/core/ids/id_generator.dart';
import 'package:tindify/core/time/clock.dart';

class _SeqIds implements IdGenerator {
  int _n = 0;
  @override
  String next() => 'it-${++_n}';
}

class _FixedClock implements Clock {
  @override
  DateTime now() => DateTime.utc(2026, 12, 19, 2, 0);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('onboard, add product, sell, verify dashboard', (tester) async {
    final db = AppDatabase(NativeDatabase.memory(), debugChecks: true);
    final notifier = AppRouterNotifier(db, false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          databaseFileProvider.overrideWithValue('/tmp/tindify-it.sqlite'),
          clockProvider.overrideWithValue(_FixedClock()),
          idGeneratorProvider.overrideWithValue(_SeqIds()),
        ],
        child: TindifyApp(router: createRouter(notifier)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Set up your store'), findsOneWidget);

    // Onboarding.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Store name'),
      'It Store',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Owner name'),
      'Nena',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Opening cash'),
      '500',
    );
    await tester.tap(find.text('Start using Tindify'));
    await tester.pumpAndSettle();
    expect(find.text('Sales (net)'), findsOneWidget);

    // Add a product.
    await tester.tap(find.text('Produkto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextFormField)).at(0),
      'Candy',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Selling price (base unit)'),
      '5',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Reference cost (puhunan)'),
      '2',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Opening stock (base units)'),
      '10',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Opening stock total cost'),
      '20',
    );
    await tester.tap(find.descendant(of: dialog, matching: find.text('Save')));
    await tester.pumpAndSettle();
    expect(find.text('Candy'), findsOneWidget);

    // Sell one unit.
    await tester.tap(find.text('Benta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Candy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete sale'));
    await tester.pumpAndSettle();
    expect(find.text('Sale S-000001 saved'), findsOneWidget);

    // Dashboard shows the sale.
    await tester.tap(find.text('Kita').last);
    await tester.pumpAndSettle();
    expect(find.text('₱5.00'), findsWidgets);

    await db.close();
  });

  testWidgets('utang sale and collection through customer screen', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory(), debugChecks: true);
    final notifier = AppRouterNotifier(db, false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          databaseFileProvider.overrideWithValue('/tmp/tindify-it2.sqlite'),
          clockProvider.overrideWithValue(_FixedClock()),
          idGeneratorProvider.overrideWithValue(_SeqIds()),
        ],
        child: TindifyApp(router: createRouter(notifier)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Store name'),
      'It Store',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Owner name'),
      'Nena',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Opening cash'),
      '500',
    );
    await tester.tap(find.text('Start using Tindify'));
    await tester.pumpAndSettle();

    // Customer.
    await tester.tap(find.text('Utang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add customer'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Customer name'),
      'Ning',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Ning'), findsOneWidget);

    // Product.
    await tester.tap(find.text('Produkto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextFormField)).at(0),
      'Candy',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Selling price (base unit)'),
      '5',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Reference cost (puhunan)'),
      '2',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Opening stock (base units)'),
      '10',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Opening stock total cost'),
      '20',
    );
    await tester.tap(find.descendant(of: dialog, matching: find.text('Save')));
    await tester.pumpAndSettle();

    // Utang sale.
    await tester.tap(find.text('Benta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Candy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Walk-in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ning (₱0.00)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Utang').first);
    await tester.pumpAndSettle();
    expect(find.text('Complete sale'), findsOneWidget);
    await tester.tap(find.text('Complete sale'));
    await tester.pumpAndSettle();
    expect(find.text('Sale S-000001 saved'), findsOneWidget);

    // Collect payment.
    await tester.tap(find.text('Utang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ning'));
    await tester.pumpAndSettle();
    expect(find.text('₱5.00'), findsWidgets);
    await tester.tap(find.text('Collect payment (Bayad)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('₱0.00'), findsWidgets);
    await db.close();
  });
}
