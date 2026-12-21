import 'package:material_ui/material_ui.dart' show Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:tindify/core/widgets/app_components.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/core/ids/id_generator.dart';
import 'package:tindify/core/time/clock.dart';
import 'package:tindify/features/cash/data/cash_service.dart';
import 'package:tindify/features/customers/data/customers_service.dart';
import 'package:tindify/features/expenses/data/expenses_service.dart';
import 'package:tindify/features/inventory/data/inventory_service.dart';
import 'package:tindify/features/onboarding/data/onboarding_service.dart';
import 'package:tindify/features/pos/data/sales_service.dart';
import 'package:tindify/features/products/data/catalog_service.dart';
import 'package:tindify/features/purchases/data/purchase_confirm_service.dart';
import 'package:tindify/features/reports/data/reports_service.dart';
import 'package:tindify/features/sales/data/sales_return_service.dart';

class DeterministicIds implements IdGenerator {
  int _n = 0;
  @override
  String next() {
    _n++;
    return 'id-${_n.toString().padLeft(6, '0')}';
  }
}

class FixedClock implements Clock {
  FixedClock(this.current);
  DateTime current;
  @override
  DateTime now() => current;
}

class TestHarness {
  TestHarness._(this.db, this.ids, this.clock);

  final AppDatabase db;
  final DeterministicIds ids;
  final FixedClock clock;

  late final CashService cash = CashService(db, ids, clock);
  late final OnboardingService onboarding = OnboardingService(db, ids, clock);
  late final CatalogService catalog = CatalogService(db, ids, clock);
  late final InventoryService inventory = InventoryService(
    db,
    ids,
    clock,
    cash,
  );
  late final SalesService sales = SalesService(db, ids, clock, cash);
  late final SalesReturnService returns = SalesReturnService(
    db,
    ids,
    clock,
    cash,
  );
  late final CustomersService customers = CustomersService(
    db,
    ids,
    clock,
    cash,
  );
  late final ExpensesService expenses = ExpensesService(db, ids, clock, cash);
  late final ReportsService reports = ReportsService(db);
  late final PurchaseConfirmService purchaseConfirm = PurchaseConfirmService(
    db,
    ids,
    clock,
    catalog,
  );

  static Future<TestHarness> create({DateTime? now, AppDatabase? db}) async {
    final ids = DeterministicIds();
    final clock = FixedClock(
      now ?? DateTime.utc(2026, 12, 19, 2, 0),
    ); // 10:00 Manila
    final database =
        db ?? AppDatabase(NativeDatabase.memory(), debugChecks: true);
    final h = TestHarness._(database, ids, clock);
    return h;
  }

  Future<TestHarness> onboarded() async {
    await onboarding.completeOnboarding(
      name: 'Sample Store',
      ownerName: 'Aling Nena',
      openingCashCentavos: 50000,
      defaultLowStockBaseQty: 5,
    );
    return this;
  }

  Future<({String cashId, String gcashId, String creditId})> methods() async {
    final all = await db.select(db.paymentMethods).get();
    return (
      cashId: all.firstWhere((m) => m.kind == 'cash').id,
      gcashId: all.firstWhere((m) => m.kind == 'ewallet').id,
      creditId: all.firstWhere((m) => m.kind == 'credit').id,
    );
  }

  Future<String> unitId(String name) async {
    final units = await db.select(db.units).get();
    return units.firstWhere((u) => u.name == name).id;
  }

  Future<String> createSimpleProduct({
    String name = 'Candy',
    int priceCentavos = 500,
    int openingQty = 10,
    int openingCostCentavos = 2000,
    int referenceCostCentavos = 200,
    int referenceCostBaseQty = 1,
    int? lowStock,
  }) async {
    final piece = await unitId('piece');
    return catalog.createProduct(
      ProductDraft(
        name: name,
        referenceCostCentavos: referenceCostCentavos,
        referenceCostBaseQty: referenceCostBaseQty,
        lowStockBaseQty: lowStock,
        units: [
          ProductUnitDraft(
            unitId: piece,
            factor: 1,
            priceCentavos: priceCentavos,
            isBase: true,
            isDefaultSale: true,
          ),
        ],
        openingStockBaseQty: openingQty,
        openingStockTotalCostCentavos: openingCostCentavos,
      ),
    );
  }

  Future<String> onlyUnitId(String productId) async {
    final units = await (db.select(
      db.productUnits,
    )..where((t) => t.productId.equals(productId))).get();
    return units.first.id;
  }
}

/// A label shown as plain [Text] or as a [WordFitText] (cards and summary
/// tiles lay out each word separately, so `find.text` misses them).
Finder findLabel(String label) => find.byWidgetPredicate(
  (w) =>
      (w is Text && w.data == label) || (w is WordFitText && w.text == label),
  description: 'label "$label"',
);
