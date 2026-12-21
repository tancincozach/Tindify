import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../features/cash/presentation/cash_screen.dart';
import '../../features/customers/presentation/customer_detail_screen.dart';
import '../../features/customers/presentation/customer_form_screen.dart';
import '../../features/customers/presentation/customer_statement_screen.dart';
import '../../features/customers/presentation/customers_screen.dart';
import '../../features/customers/presentation/record_credit_purchase_screen.dart';
import '../../features/customers/presentation/record_payment_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/expenses/presentation/expenses_screen.dart';
import '../../features/inventory/presentation/inventory_screen.dart';
import '../../features/onboarding/data/intro_store.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/onboarding/presentation/welcome_screen.dart';
import '../../features/pos/presentation/pos_screen.dart';
import '../../features/products/presentation/products_screen.dart';
import '../../features/receipt_scanning/presentation/receipt_capture_screen.dart';
import '../../features/receipt_scanning/presentation/receipt_preview_screen.dart';
import '../../features/receipt_scanning/presentation/receipt_processing_screen.dart';
import '../../features/receipt_scanning/presentation/receipt_review_screen.dart';
import '../../features/receipt_scanning/presentation/receipt_line_editor_screen.dart';
import '../../features/receipt_scanning/presentation/receipt_confirm_screen.dart';
import '../../features/receipt_scanning/presentation/receipt_scan_routes.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/sales/presentation/sale_detail_screen.dart';
import '../../features/sales/presentation/sales_screen.dart';
import '../../features/settings/presentation/lock_screen.dart';
import '../../features/settings/presentation/more_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../localization/generated/app_localizations.dart';

class AppRouterNotifier extends ChangeNotifier {
  AppRouterNotifier(
    AppDatabase db,
    bool initialHasStore, {
    bool initiallyLocked = false,
    this._introCompleted = true,
    this._introStore,
  }) : _hasStore = initialHasStore,
       _locked = initiallyLocked {
    _sub = db.watchStore().listen((store) {
      final value = store != null;
      if (value != _hasStore) {
        _hasStore = value;
        notifyListeners();
      }
    });
  }

  bool _hasStore;
  bool _locked;
  bool _introCompleted;
  final IntroStore? _introStore;
  late final StreamSubscription<Store?> _sub;

  bool get hasStore => _hasStore;
  bool get locked => _locked;
  bool get introCompleted => _introCompleted;

  void unlock() {
    _locked = false;
    notifyListeners();
  }

  /// Persists completion of the first-launch introduction so it is shown
  /// once, then moves on to store setup.
  Future<void> completeIntro() async {
    await _introStore?.markCompleted();
    _introCompleted = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

/// Redirect rules, kept pure for testing. New installs see the intro, then
/// store setup; existing stores never see either.
String? redirectFor(AppRouterNotifier n, String loc) {
  if (!n.hasStore) {
    if (!n.introCompleted) return loc == '/welcome' ? null : '/welcome';
    return loc == '/onboarding' ? null : '/onboarding';
  }
  if (loc == '/onboarding' || loc == '/welcome') return '/';
  if (n.locked && loc != '/lock') return '/lock';
  if (!n.locked && loc == '/lock') return '/';
  return null;
}

GoRouter createRouter(AppRouterNotifier notifier) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: notifier,
    redirect: (context, state) => redirectFor(notifier, state.matchedLocation),
    routes: [
      GoRoute(
        path: '/welcome',
        builder: (context, state) =>
            WelcomeScreen(onCompleted: notifier.completeIntro),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/lock',
        builder: (context, state) => LockScreen(notifier: notifier),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pos',
                builder: (context, state) => const PosScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/products',
                builder: (context, state) => const ProductsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/customers',
                builder: (context, state) => const CustomersScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/reports',
                builder: (context, state) => const ReportsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/customers/new',
        builder: (context, state) => const CustomerFormScreen(),
      ),
      GoRoute(
        path: '/customers/:id',
        builder: (context, state) =>
            CustomerDetailScreen(customerId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (context, state) =>
                CustomerFormScreen(customerId: state.pathParameters['id']),
          ),
          GoRoute(
            path: 'purchase',
            builder: (context, state) => RecordCreditPurchaseScreen(
              customerId: state.pathParameters['id']!,
            ),
          ),
          GoRoute(
            path: 'payment',
            builder: (context, state) =>
                RecordPaymentScreen(customerId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: 'statement',
            builder: (context, state) => CustomerStatementScreen(
              customerId: state.pathParameters['id']!,
            ),
          ),
        ],
      ),
      GoRoute(path: '/more', builder: (context, state) => const MoreScreen()),
      GoRoute(
        path: '/inventory',
        builder: (context, state) => const InventoryScreen(),
      ),
      GoRoute(
        path: ReceiptScanRoutes.capture,
        builder: (context, state) => const ReceiptCaptureScreen(),
      ),
      GoRoute(
        path: ReceiptScanRoutes.previewPattern,
        builder: (context, state) =>
            ReceiptPreviewScreen(draftId: state.pathParameters['draftId']!),
      ),
      GoRoute(
        path: ReceiptScanRoutes.processingPattern,
        builder: (context, state) =>
            ReceiptProcessingScreen(draftId: state.pathParameters['draftId']!),
      ),
      GoRoute(
        path: ReceiptScanRoutes.reviewPattern,
        builder: (context, state) =>
            ReceiptReviewScreen(draftId: state.pathParameters['draftId']!),
      ),
      GoRoute(
        path: ReceiptScanRoutes.linePattern,
        builder: (context, state) => ReceiptLineEditorScreen(
          draftId: state.pathParameters['draftId']!,
          lineId: state.pathParameters['lineId']!,
        ),
      ),
      GoRoute(
        path: ReceiptScanRoutes.confirmPattern,
        builder: (context, state) =>
            ReceiptConfirmScreen(draftId: state.pathParameters['draftId']!),
      ),
      GoRoute(
        path: ReceiptScanRoutes.purchasePattern,
        builder: (context, state) => ReceiptPurchaseSavedScreen(
          purchaseId: state.pathParameters['purchaseId']!,
          alreadySaved: state.uri.queryParameters['existing'] == '1',
        ),
      ),
      GoRoute(path: '/sales', builder: (context, state) => const SalesScreen()),
      GoRoute(
        path: '/sales/:id',
        builder: (context, state) =>
            SaleDetailScreen(saleId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/expenses',
        builder: (context, state) => const ExpensesScreen(),
      ),
      GoRoute(path: '/cash', builder: (context, state) => const CashScreen()),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  );
}

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final onHome = navigationShell.currentIndex == 0;
    return PopScope(
      // Android back from another tab returns Home before leaving the app.
      canPop: onHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) navigationShell.goBranch(0);
      },
      child: Scaffold(
        // Tabs get their own messenger so a snackbar lands in the tab's
        // Scaffold and rises above its floating button and order panel,
        // instead of in this shell where it covered them.
        body: ScaffoldMessenger(child: navigationShell),
        bottomNavigationBar: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (index) => navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          ),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: l.navHome,
            ),
            NavigationDestination(
              icon: const Icon(Icons.point_of_sale_outlined),
              selectedIcon: const Icon(Icons.point_of_sale),
              label: l.navBenta,
            ),
            NavigationDestination(
              icon: const Icon(Icons.inventory_2_outlined),
              selectedIcon: const Icon(Icons.inventory_2),
              label: l.navProdukto,
            ),
            NavigationDestination(
              icon: const Icon(Icons.people_outline),
              selectedIcon: const Icon(Icons.people),
              label: l.navUtang,
            ),
            NavigationDestination(
              icon: const Icon(Icons.bar_chart_outlined),
              selectedIcon: const Icon(Icons.bar_chart),
              label: l.navReports,
            ),
          ],
        ),
      ),
    );
  }
}
