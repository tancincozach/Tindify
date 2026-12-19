import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
    expect(find.text('Sales (net)'), findsOneWidget);
    expect(find.text('Cash collected'), findsOneWidget);
    expect(find.text('Kita'), findsWidgets);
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
}
