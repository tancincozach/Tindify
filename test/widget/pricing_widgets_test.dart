import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tindify/app/localization/generated/app_localizations.dart';
import 'package:tindify/app/providers.dart';
import 'package:tindify/app/theme/app_theme.dart';
import 'package:tindify/core/widgets/app_components.dart';
import 'package:tindify/features/products/presentation/products_screen.dart';
import 'package:tindify/features/settings/presentation/settings_screen.dart';

import '../helpers/test_helpers.dart';

Future<void> _pump(WidgetTester tester, TestHarness h, Widget home) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(h.db)],
      child: MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _dispose(WidgetTester tester, TestHarness h) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  await h.db.close();
}

void main() {
  testWidgets('settings: 3% default, live preview, validation and save', (
    tester,
  ) async {
    final h = await (await TestHarness.create()).onboarded();
    await _pump(tester, h, const SettingsScreen());

    expect(find.text('Pricing & Profit Settings'), findsOneWidget);
    expect(
      find.text(
        'This percentage is used to calculate the suggested selling price '
        'of your products based on their purchase cost.',
      ),
      findsOneWidget,
    );
    final field = find.byKey(const ValueKey('default-profit-field'));
    expect(tester.widget<TextField>(field).controller!.text, '3');
    expect(find.text('₱100.00'), findsOneWidget);
    expect(find.text('₱3.00'), findsOneWidget);
    expect(find.text('₱103.00'), findsOneWidget);

    PrimaryButton save() => tester.widget<PrimaryButton>(
      find.widgetWithText(PrimaryButton, 'Save'),
    );
    expect(save().onPressed, isNull, reason: 'unchanged value');

    // The preview follows every keystroke.
    await tester.enterText(field, '10');
    await tester.pump();
    expect(find.text('₱10.00'), findsOneWidget);
    expect(find.text('₱110.00'), findsOneWidget);
    await tester.enterText(field, '2.5');
    await tester.pump();
    expect(find.text('₱2.50'), findsOneWidget);
    expect(find.text('₱102.50'), findsOneWidget);

    // Invalid input shows a message, blanks the preview and blocks saving.
    for (final (input, message) in [
      ('-2', 'Percentage cannot be negative'),
      ('', 'Enter a percentage'),
      ('abc', 'Enter a number, like 3 or 2.5'),
      ('1.234', 'Use up to 2 decimal places'),
      ('1500', 'Maximum is 1000%'),
    ]) {
      await tester.enterText(field, input);
      await tester.pump();
      expect(find.text(message), findsOneWidget, reason: input);
      expect(save().onPressed, isNull, reason: input);
      expect(find.text('₱103.00'), findsNothing);
    }

    await tester.enterText(field, '2.5');
    await tester.pump();
    expect(save().onPressed, isNotNull);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Default profit percentage saved'), findsOneWidget);
    final stored = await tester.runAsync(
      () => h.db.setting('pricing.default_profit_bp'),
    );
    expect(stored, '250');
    expect(save().onPressed, isNull, reason: 'saved value is current');

    await _dispose(tester, h);
  });

  testWidgets('add product: suggestion from cost, override, then apply', (
    tester,
  ) async {
    final h = await (await TestHarness.create()).onboarded();
    await _pump(tester, h, const ProductsScreen());
    // The button awaits drift `watch…().first` before opening the dialog;
    // tap in real time so those queries can complete.
    await tester.runAsync(() async {
      await tester.tap(find.text('Add product'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(
      find.text('Enter the purchase cost to get a suggested price'),
      findsOneWidget,
    );
    expect(find.text('Blank uses the store default (3%)'), findsOneWidget);
    await tester.enterText(_field('Reference cost (puhunan)'), '100');
    await tester.pump();
    expect(find.text('Suggested ₱103.00 · profit ₱3.00 (3%)'), findsOneWidget);

    // Accepting the suggestion fills the price; it stays editable.
    final price = _field('Selling price (base unit)');
    await tester.tap(find.text('Use suggested'));
    await tester.pump();
    expect(
      tester
          .widget<EditableText>(
            find.descendant(of: price, matching: find.byType(EditableText)),
          )
          .controller
          .text,
      '103.00',
    );

    // A product-specific percentage takes precedence over the default.
    await tester.enterText(
      find.byKey(const ValueKey('product-profit-field')),
      '10',
    );
    await tester.pump();
    expect(
      find.text('Suggested ₱110.00 · profit ₱10.00 (10%)'),
      findsOneWidget,
    );
    // The typed price is not overwritten until the owner asks.
    expect(
      tester
          .widget<EditableText>(
            find.descendant(of: price, matching: find.byType(EditableText)),
          )
          .controller
          .text,
      '103.00',
    );

    // Manual override wins: save with a hand-typed price.
    await tester.enterText(price, '105');
    await tester.enterText(find.byType(TextFormField).first, 'Soap');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
    await tester.pumpAndSettle();

    final saved = await tester.runAsync(() async {
      final p = await h.db.select(h.db.products).getSingle();
      final u = await h.db.select(h.db.productUnits).getSingle();
      return (p.profitPercentBp, u.priceCentavos);
    });
    expect(saved, (1000, 10500));

    await _dispose(tester, h);
  });
}

/// The text field under a board-style label above it.
Finder _field(String label) => find.descendant(
  of: find.widgetWithText(FieldLabel, label),
  matching: find.byType(TextFormField),
);
