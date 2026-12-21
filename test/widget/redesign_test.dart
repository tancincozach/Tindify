import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:tindify/features/customers/presentation/customer_form_screen.dart';
import 'package:tindify/features/customers/presentation/customer_detail_screen.dart';
import 'package:tindify/features/customers/presentation/customer_statement_screen.dart';
import 'package:tindify/features/dashboard/presentation/dashboard_screen.dart';
import 'package:tindify/app/app.dart';
import 'package:tindify/app/localization/generated/app_localizations.dart';
import 'package:tindify/app/providers.dart';
import 'package:tindify/app/router/app_router.dart';
import 'package:tindify/app/theme/app_theme.dart';
import 'package:tindify/app/theme/tindify_tokens.dart';
import 'package:tindify/core/widgets/app_components.dart';
import 'package:tindify/features/customers/presentation/customers_screen.dart';
import 'package:tindify/features/customers/presentation/record_credit_purchase_screen.dart';
import 'package:tindify/features/customers/presentation/record_payment_screen.dart';
import 'package:tindify/features/onboarding/data/intro_store.dart';

import '../helpers/test_helpers.dart';

double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// Pumps [path] behind a home route, so screens that pop have somewhere to go.
Future<GoRouter> _pumpRoute(
  WidgetTester tester,
  TestHarness h,
  String path,
  Widget Function(String id) builder,
) async {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('home')),
      ),
      GoRoute(
        path: '/x/:id',
        builder: (_, state) => builder(state.pathParameters['id']!),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(h.db),
        clockProvider.overrideWithValue(h.clock),
        idGeneratorProvider.overrideWithValue(h.ids),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  router.push(path);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  group('design system', () {
    test('primary actions use the accessible teal', () {
      final theme = AppTheme.light();
      expect(theme.colorScheme.primary, TindifyColors.tealDark);
      // WCAG AA for normal text on filled buttons.
      expect(_contrast(Colors.white, TindifyColors.tealDark), greaterThan(4.5));
      expect(_contrast(Colors.white, TindifyColors.navy), greaterThan(7));
      // Bright brand teal is decorative only.
      expect(_contrast(Colors.white, TindifyColors.teal), lessThan(4.5));
    });

    test('initials avatar', () {
      expect(InitialsAvatar.initialsOf('Juan Dela Cruz'), 'JD');
      expect(InitialsAvatar.initialsOf('maria'), 'M');
      expect(InitialsAvatar.initialsOf('  '), '?');
    });
  });

  group('first launch', () {
    test('redirect: intro, then setup; existing stores skip both', () async {
      final h = await TestHarness.create();
      final fresh = AppRouterNotifier(h.db, false, introCompleted: false);
      expect(redirectFor(fresh, '/'), '/welcome');
      expect(redirectFor(fresh, '/welcome'), isNull);
      await fresh.completeIntro();
      expect(redirectFor(fresh, '/welcome'), '/onboarding');
      final existing = AppRouterNotifier(h.db, true, introCompleted: false);
      expect(redirectFor(existing, '/welcome'), '/');
      expect(redirectFor(existing, '/'), isNull);
      fresh.dispose();
      existing.dispose();
      await h.db.close();
    });

    testWidgets('skipping the intro persists and opens store setup', (
      tester,
    ) async {
      final h = await TestHarness.create();
      final store = InMemoryIntroStore();
      final notifier = AppRouterNotifier(
        h.db,
        false,
        introCompleted: false,
        introStore: store,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(h.db)],
          child: TindifyApp(router: createRouter(notifier)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Run your store with ease'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(store.completed, isTrue);
      expect(find.text('Set up your store'), findsOneWidget);
      await h.db.close();
    });

    testWidgets('next walks the pages, then get started finishes', (
      tester,
    ) async {
      final h = await TestHarness.create();
      final store = InMemoryIntroStore();
      final notifier = AppRouterNotifier(
        h.db,
        false,
        introCompleted: false,
        introStore: store,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(h.db)],
          child: TindifyApp(router: createRouter(notifier)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Track sales and stock'), findsOneWidget);
      expect(store.completed, isFalse);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Keep track of credit'), findsOneWidget);
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();
      expect(store.completed, isTrue);
      expect(find.text('Set up your store'), findsOneWidget);
      await h.db.close();
    });
  });

  group('utang', () {
    testWidgets('list filters by balance status', (tester) async {
      final h = await TestHarness.create();
      await h.onboarded();
      await h.customers.createCustomer(
        name: 'Juan Dela Cruz',
        openingBalanceCentavos: 25000,
      );
      await h.customers.createCustomer(name: 'Maria Santos');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(h.db)],
          child: MaterialApp(
            theme: AppTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const CustomersScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Juan Dela Cruz'), findsOneWidget);
      expect(find.text('Maria Santos'), findsOneWidget);
      await tester.tap(find.text('Settled (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Juan Dela Cruz'), findsNothing);
      expect(find.text('Maria Santos'), findsOneWidget);
      await tester.tap(find.text('With balance (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Juan Dela Cruz'), findsOneWidget);
      expect(find.text('₱250.00'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await h.db.close();
    });

    testWidgets('payment validates against the balance and saves atomically', (
      tester,
    ) async {
      final h = await TestHarness.create();
      await h.onboarded();
      final id = await h.customers.createCustomer(
        name: 'Juan Dela Cruz',
        openingBalanceCentavos: 25000,
      );
      await _pumpRoute(
        tester,
        h,
        '/x/$id',
        (id) => RecordPaymentScreen(customerId: id),
      );
      final amount = find.byType(TextField).first;
      await tester.enterText(amount, '300');
      await tester.pumpAndSettle();
      expect(
        find.text('Amount is more than the outstanding balance'),
        findsOneWidget,
      );
      final save = find.widgetWithText(FilledButton, 'Save payment');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);

      await tester.enterText(amount, '100');
      await tester.pumpAndSettle();
      // The remaining-balance bar sits below the fold on the test surface.
      await tester.scrollUntilVisible(
        find.text('₱150.00'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('₱150.00'), findsOneWidget); // remaining balance
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      final customer = await tester.runAsync(
        () => (h.db.select(
          h.db.customers,
        )..where((t) => t.id.equals(id))).getSingle(),
      );
      expect(customer!.balanceCentavos, 15000);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await h.db.close();
    });

    testWidgets('credit purchase charges the ledger through checkout', (
      tester,
    ) async {
      final h = await TestHarness.create();
      await h.onboarded();
      await h.createSimpleProduct(name: 'Kopiko', priceCentavos: 1000);
      final id = await h.customers.createCustomer(name: 'Juan Dela Cruz');
      await _pumpRoute(
        tester,
        h,
        '/x/$id',
        (id) => RecordCreditPurchaseScreen(customerId: id),
      );
      await tester.tap(find.text('Kopiko · piece'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Increase'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Save credit purchase'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);

      final customer = await tester.runAsync(
        () => (h.db.select(
          h.db.customers,
        )..where((t) => t.id.equals(id))).getSingle(),
      );
      expect(customer!.balanceCentavos, 2000);
      final ledger = (await tester.runAsync(
        () => (h.db.select(
          h.db.customerLedger,
        )..where((t) => t.customerId.equals(id))).get(),
      ))!;
      expect(ledger.single.type, 'CHARGE');
      expect(ledger.single.amountCentavos, 2000);
      final cash = (await tester.runAsync(
        () => h.db.select(h.db.cashMovements).get(),
      ))!;
      expect(cash.where((m) => m.type == 'SALE'), isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await h.db.close();
    });
  });

  group('large text on a small phone', () {
    // Real fonts: the default test font draws every glyph a full em wide and
    // would report overflows that never happen on a phone.
    setUpAll(() async {
      for (final (family, files) in const [
        ('Inter', ['Regular', 'Medium', 'SemiBold', 'Bold']),
        ('Poppins', ['Medium', 'SemiBold', 'Bold']),
      ]) {
        final loader = FontLoader(family);
        for (final f in files) {
          loader.addFont(rootBundle.load('assets/fonts/$family-$f.ttf'));
        }
        await loader.load();
      }
    });

    Future<String> pumpAtSmallSize(
      WidgetTester tester,
      TestHarness h,
      String path,
      Widget Function(String id) builder,
    ) async {
      // 360 x 640 dp at 1.3x text, the size that broke Home and the statement.
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pumpRoute(tester, h, path, builder);
      return path;
    }

    testWidgets('home, account and statement lay out without overflow', (
      tester,
    ) async {
      final h = await TestHarness.create();
      await h.onboarded();
      final id = await tester.runAsync(
        () => h.customers.createCustomer(
          name: 'Juan Dela Cruz',
          contact: '09171234567',
          creditLimitCentavos: 100000,
          openingBalanceCentavos: 1500,
        ),
      );
      for (final (path, builder) in <(String, Widget Function(String))>[
        ('/x/home', (_) => const DashboardScreen()),
        ('/x/$id', (cid) => CustomerDetailScreen(customerId: cid)),
        ('/x/$id', (cid) => CustomerStatementScreen(customerId: cid)),
      ]) {
        await pumpAtSmallSize(tester, h, path, builder);
        // Any RenderFlex overflow is reported as an exception.
        expect(tester.takeException(), isNull, reason: path);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await h.db.close();
    });
  });

  testWidgets('form Save stays above the on-screen keyboard', (tester) async {
    final h = await TestHarness.create();
    await h.onboarded();
    // 400 x 800 dp phone with a 300 dp keyboard open.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 2;
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(tester.view.reset);
    await _pumpRoute(tester, h, '/x/new', (_) => const CustomerFormScreen());
    final save = tester.getRect(find.widgetWithText(PrimaryButton, 'Save'));
    expect(save.bottom, lessThanOrEqualTo(800 - 300));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await h.db.close();
  });
}
