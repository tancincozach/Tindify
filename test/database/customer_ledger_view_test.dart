import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Locale;
import 'package:tindify/app/localization/generated/app_localizations.dart';
import 'package:tindify/features/customers/presentation/statement_pdf.dart';
import 'package:tindify/features/customers/domain/customer_ledger_view.dart';
import 'package:tindify/features/pos/data/sales_service.dart';

import '../helpers/test_helpers.dart';

void main() {
  // The PDF test loads the bundled Inter font through rootBundle.
  TestWidgetsFlutterBinding.ensureInitialized();

  late TestHarness h;

  setUp(() async {
    h = await TestHarness.create();
    await h.onboarded();
  });

  tearDown(() => h.db.close());

  /// Opening utang ₱100, a ₱10 credit purchase of 2 candies, ₱30 paid in cash.
  Future<String> seedAccount() async {
    final customerId = await h.customers.createCustomer(
      name: 'Juan Dela Cruz',
      contact: '0917 000 0000',
      openingBalanceCentavos: 10000,
    );
    final productId = await h.createSimpleProduct();
    final unitId = await h.onlyUnitId(productId);
    final m = await h.methods();
    h.clock.current = h.clock.current.add(const Duration(minutes: 1));
    await h.sales.checkout(
      CheckoutRequest(
        saleId: h.ids.next(),
        lines: [CheckoutLineRequest(productUnitId: unitId, baseQty: 2)],
        confirmedTotalCentavos: 1000,
        payments: [
          PaymentAllocationRequest(
            paymentMethodId: m.creditId,
            amountCentavos: 1000,
          ),
        ],
        customerId: customerId,
      ),
    );
    h.clock.current = h.clock.current.add(const Duration(minutes: 1));
    await h.customers.collectPayment(
      customerId: customerId,
      amountCentavos: 3000,
      paymentMethodId: m.cashId,
    );
    return customerId;
  }

  test('ledger entries carry receipt, items and payment method', () async {
    final id = await seedAccount();
    final entries = await h.customers.watchLedgerEntries(id).first;
    expect(entries.map((e) => e.entry.type), [
      'PAYMENT',
      'CHARGE',
      'OPENING_BALANCE',
    ]);
    final charge = entries[1];
    expect(charge.receiptNo, isNotNull);
    expect(charge.itemCount, 1);
    expect(charge.itemNames, ['Candy']);
    expect(charge.isPurchase, isTrue);
    expect(entries.first.paymentMethodName, isNotNull);
    expect(entries.first.isPayment, isTrue);
  });

  test(
    'totals: purchases include opening utang, payments are positive',
    () async {
      final id = await seedAccount();
      final entries = await h.customers.watchLedgerEntries(id).first;
      final totals = LedgerTotals.of(entries.map((e) => e.entry));
      expect(totals.purchasesCentavos, 11000);
      expect(totals.paymentsCentavos, 3000);
      final customer = await h.customers.watchCustomer(id).first;
      // The balance equals the ledger sum.
      expect(
        customer!.balanceCentavos,
        entries.fold<int>(0, (a, e) => a + e.entry.amountCentavos),
      );
      expect(customer.balanceCentavos, 8000);
    },
  );

  test('statement splits opening and closing around the range', () async {
    final id = await seedAccount();
    final entries = await h.customers.watchLedgerEntries(id).first;
    final opening = entries.last.entry.occurredAt;
    final s = CustomerStatement.build(
      entries,
      startUtc: opening.add(const Duration(seconds: 30)),
      endUtc: opening.add(const Duration(days: 1)),
    );
    expect(s.openingBalanceCentavos, 10000);
    expect(s.entries.map((e) => e.entry.type), ['CHARGE', 'PAYMENT']);
    expect(s.totals.purchasesCentavos, 1000);
    expect(s.totals.paymentsCentavos, 3000);
    expect(s.closingBalanceCentavos, 8000);
  });

  test('credit purchase never reaches the cash drawer', () async {
    await seedAccount();
    final movements = await h.db.select(h.db.cashMovements).get();
    expect(movements.where((m) => m.type == 'SALE'), isEmpty);
    expect(
      movements.where((m) => m.type == 'COLLECTION').single.amountCentavos,
      3000,
    );
  });

  test(
    'filterCustomers searches name or contact and filters by balance',
    () async {
      await seedAccount();
      await h.customers.createCustomer(name: 'Maria Santos');
      final all = await h.customers.watchCustomers().first;
      expect(filterCustomers(all, query: 'juan'), hasLength(1));
      expect(filterCustomers(all, query: '0917'), hasLength(1));
      expect(
        filterCustomers(all, filter: CustomerFilter.withBalance).single.name,
        'Juan Dela Cruz',
      );
      expect(
        filterCustomers(all, filter: CustomerFilter.settled).single.name,
        'Maria Santos',
      );
      expect(filterCustomers(all, query: 'zzz'), isEmpty);
    },
  );

  test('payment preview validates against the balance', () {
    const ok = PaymentPreview(
      previousBalanceCentavos: 8000,
      paymentCentavos: 3000,
    );
    expect(ok.remainingCentavos, 5000);
    expect(ok.isValid, isTrue);
    const over = PaymentPreview(
      previousBalanceCentavos: 8000,
      paymentCentavos: 8001,
    );
    expect(over.exceedsBalance, isTrue);
    expect(over.isValid, isFalse);
    const zero = PaymentPreview(
      previousBalanceCentavos: 8000,
      paymentCentavos: 0,
    );
    expect(zero.isValid, isFalse);
  });

  test('statement exports as a PDF with the bundled font', () async {
    final id = await seedAccount();
    final customer = await (h.db.select(
      h.db.customers,
    )..where((c) => c.id.equals(id))).getSingle();
    final entries = await h.customers.watchLedgerEntries(id).first;
    final statement = CustomerStatement.build(
      entries,
      startUtc: DateTime.utc(2026, 11, 30, 16),
      endUtc: DateTime.utc(2026, 12, 19, 16),
    );
    final bytes = await buildStatementPdf(
      l: lookupAppLocalizations(const Locale('en')),
      storeName: 'Sample Store',
      customer: customer,
      rangeLabel: 'Dec 1 – Dec 19, 2026',
      statement: statement,
      generatedAtUtc: h.clock.now(),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(2000));
  });
}
