import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tindify/app/localization/generated/app_localizations.dart';
import 'package:tindify/app/providers.dart';
import 'package:tindify/app/theme/app_theme.dart';
import 'package:tindify/core/widgets/app_components.dart';
import 'package:tindify/features/products/presentation/products_screen.dart';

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

Future<void> _openAddProduct(WidgetTester tester) async {
  await tester.runAsync(() async {
    await tester.tap(find.text('Add product'));
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.descendant(
  of: find.widgetWithText(FieldLabel, label),
  matching: find.byType(TextFormField),
);

void main() {
  testWidgets('add product: Back with unsaved input asks before discarding', (
    tester,
  ) async {
    final h = await (await TestHarness.create()).onboarded();
    await _pump(tester, h, const ProductsScreen());
    await _openAddProduct(tester);

    // An untouched form closes without asking.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    await _openAddProduct(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Kape');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Kape'), findsOneWidget, reason: 'input kept');

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    await _dispose(tester, h);
  });

  testWidgets('add product: a failed Save reveals the invalid field', (
    tester,
  ) async {
    final h = await (await TestHarness.create()).onboarded();
    await _pump(tester, h, const ProductsScreen());
    await _openAddProduct(tester);

    await tester.enterText(find.byType(TextFormField).first, 'Kape');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
    await tester.pumpAndSettle();

    // Still open, with the cost error on screen and focused.
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('This field is required'), findsWidgets);
    final cost = _field('Cost per piece');
    final editable = tester.widget<EditableText>(
      find.descendant(of: cost, matching: find.byType(EditableText)),
    );
    expect(editable.focusNode.hasFocus, isTrue);

    await _dispose(tester, h);
  });

  testWidgets('add product: price follows cost; stock value is derived', (
    tester,
  ) async {
    final h = await (await TestHarness.create()).onboarded();
    await _pump(tester, h, const ProductsScreen());
    await _openAddProduct(tester);

    await tester.enterText(find.byType(TextFormField).first, 'Kape');
    await tester.enterText(_field('Cost per piece'), '10');
    await tester.enterText(_field('Stock on hand (piece)'), '20');
    await tester.pump();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    final saved = await tester.runAsync(() async {
      final u = await h.db.select(h.db.productUnits).getSingle();
      final p = await h.db.select(h.db.products).getSingle();
      return (u.priceCentavos, p.onHandBaseQty);
    });
    expect(saved, (1030, 20));

    await _dispose(tester, h);
  });
}
