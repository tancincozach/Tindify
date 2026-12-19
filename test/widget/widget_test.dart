import 'package:flutter_test/flutter_test.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tindify/features/pos/data/sales_service.dart';
import 'package:tindify/app/app.dart';
import 'package:tindify/app/providers.dart';
import 'package:tindify/app/router/app_router.dart';

import '../helpers/test_helpers.dart';

void main() {
  testWidgets('no store redirects to onboarding', (tester) async {
    final h = await TestHarness.create();
    final notifier = AppRouterNotifier(h.db, false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(h.db)],
        child: TindifyApp(router: createRouter(notifier)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Set up your store'), findsOneWidget);
    await h.db.close();
  });

  testWidgets('existing store shows themed dashboard', (tester) async {
    final h = await TestHarness.create();
    await h.onboarded();
    final notifier = AppRouterNotifier(h.db, true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          clockProvider.overrideWithValue(h.clock),
          idGeneratorProvider.overrideWithValue(h.ids),
        ],
        child: TindifyApp(router: createRouter(notifier)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Cash collected'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sales (net)'), findsOneWidget);
    expect(find.text('Cash collected'), findsOneWidget);
    // Redesigned navigation: Home · Benta · Produkto · Utang · Reports.
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Utang'), findsWidgets);
    await h.db.close();
  });

  testWidgets('onboarding validation shows localized messages', (tester) async {
    final h = await TestHarness.create();
    final notifier = AppRouterNotifier(h.db, false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(h.db)],
        child: TindifyApp(router: createRouter(notifier)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start using Tindify'));
    await tester.pump();
    expect(find.text('This field is required'), findsWidgets);
    await h.db.close();
  });

  testWidgets('locked app redirects to lock screen', (tester) async {
    final h = await TestHarness.create();
    await h.onboarded();
    final notifier = AppRouterNotifier(h.db, true, initiallyLocked: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(h.db)],
        child: TindifyApp(router: createRouter(notifier)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unlock'), findsOneWidget);
    expect(find.text('Sales (net)'), findsNothing);
    await h.db.close();
  });

  testWidgets('dashboard renders best-seller chart after sales', (
    tester,
  ) async {
    final h = await TestHarness.create();
    await h.onboarded();
    final productId = await h.createSimpleProduct();
    final m = await h.methods();
    final pu = await h.onlyUnitId(productId);
    await h.sales.checkout(
      CheckoutRequest(
        saleId: h.ids.next(),
        lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 1)],
        confirmedTotalCentavos: 500,
        payments: [
          PaymentAllocationRequest(
            paymentMethodId: m.cashId,
            amountCentavos: 500,
          ),
        ],
      ),
    );
    final notifier = AppRouterNotifier(h.db, true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          clockProvider.overrideWithValue(h.clock),
          idGeneratorProvider.overrideWithValue(h.ids),
        ],
        child: TindifyApp(router: createRouter(notifier)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byType(BarChart),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(BarChart), findsOneWidget);
    expect(find.text('₱5.00'), findsWidgets);
    await h.db.close();
  });
}
