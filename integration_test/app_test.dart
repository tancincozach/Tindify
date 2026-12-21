import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tindify/core/widgets/app_components.dart';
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
      find.widgetWithText(TextFormField, 'Cash in the drawer now'),
      '500',
    );
    await tester.tap(find.text('Start using Tindify'));
    await tester.pumpAndSettle();
    // A new store starts on the getting-started checklist.
    expect(find.text('Get your store ready'), findsOneWidget);

    // Add a product.
    await tester.tap(_tab('Products'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextFormField)).at(0),
      'Candy',
    );
    await tester.enterText(_field('Selling price per piece'), '5');
    await tester.enterText(_field('Cost per piece'), '2');
    await tester.enterText(_field('Stock on hand (piece)'), '10');
    await tester.tap(find.descendant(of: dialog, matching: find.text('Save')));
    await tester.pumpAndSettle();
    expect(find.text('Candy'), findsOneWidget);

    // Sell one unit.
    await tester.tap(_tab('Sell'));
    await tester.pumpAndSettle();
    // Tapping a product adds one unit.
    await tester.tap(find.text('Candy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete sale'));
    await tester.pumpAndSettle();
    expect(find.text('Sale saved'), findsOneWidget);
    expect(find.textContaining('Receipt S-000001'), findsOneWidget);
    await tester.tap(find.text('New sale'));
    await tester.pumpAndSettle();

    // Dashboard shows the sale.
    await tester.tap(_tab('Home'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('₱5.00').first,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('₱5.00'), findsWidgets);

    // Unmount first so live drift streams are cancelled before closing.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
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
      find.widgetWithText(TextFormField, 'Cash in the drawer now'),
      '500',
    );
    await tester.tap(find.text('Start using Tindify'));
    await tester.pumpAndSettle();

    // Customer.
    await tester.tap(_tab('Credit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add customer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('customer-name')), 'Ning');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Ning'), findsOneWidget);
    // Let the "Customer saved" snackbar clear before using other FABs.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Product.
    await tester.tap(_tab('Products'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextFormField)).at(0),
      'Candy',
    );
    await tester.enterText(_field('Selling price per piece'), '5');
    await tester.enterText(_field('Cost per piece'), '2');
    await tester.enterText(_field('Stock on hand (piece)'), '10');
    await tester.tap(find.descendant(of: dialog, matching: find.text('Save')));
    await tester.pumpAndSettle();

    // Utang sale.
    await tester.tap(_tab('Sell'));
    await tester.pumpAndSettle();
    // Tapping a product adds one unit.
    await tester.tap(find.text('Candy'));
    await tester.pumpAndSettle();
    // The order panel starts collapsed; open it to pick the customer.
    await tester.tap(find.textContaining('Current order'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Walk-in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ning (₱0.00)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash').last);
    await tester.pumpAndSettle();
    // The method menu opens above the tab bar, so its item is the last match.
    await tester.tap(find.text('Credit').last);
    await tester.pumpAndSettle();
    expect(find.text('Complete sale'), findsOneWidget);
    await tester.tap(find.text('Complete sale'));
    await tester.pumpAndSettle();
    expect(find.text('Sale saved'), findsOneWidget);
    expect(find.textContaining('Receipt S-000001'), findsOneWidget);
    await tester.tap(find.text('New sale'));
    await tester.pumpAndSettle();

    // Collect payment.
    await tester.tap(_tab('Credit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ning'));
    await tester.pumpAndSettle();
    expect(find.text('₱5.00'), findsWidgets);
    await tester.tap(_label('Record payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay full balance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save payment'));
    await tester.pumpAndSettle();
    expect(find.text('₱0.00'), findsWidgets);
    // Unmount first so live drift streams are cancelled before closing.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  });
}

/// A bottom-navigation tab (Home also shows these labels as quick-access cards).
Finder _tab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

/// The text field under a board-style label above it.
Finder _field(String label) => find.descendant(
  of: find.widgetWithText(FieldLabel, label),
  matching: find.byType(TextFormField),
);

/// A label shown as plain [Text] or as a [WordFitText] (cards and summary
/// tiles lay out each word separately, so `find.text` misses them).
Finder _label(String label) => find.byWidgetPredicate(
  (w) =>
      (w is Text && w.data == label) || (w is WordFitText && w.text == label),
);
