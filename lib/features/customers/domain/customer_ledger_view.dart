import '../../../core/database/app_database.dart';

/// A customer ledger entry with the context the UI needs to describe it
/// (receipt and items for a credit purchase, method for a payment).
class LedgerEntryView {
  const LedgerEntryView({
    required this.entry,
    this.receiptNo,
    this.itemCount = 0,
    this.itemNames = const [],
    this.paymentMethodName,
  });

  final CustomerLedgerData entry;
  final String? receiptNo;
  final int itemCount;
  final List<String> itemNames;
  final String? paymentMethodName;

  bool get isPurchase =>
      entry.type == 'CHARGE' || entry.type == 'OPENING_BALANCE';
  bool get isPayment => entry.type == 'PAYMENT';
}

enum CustomerFilter { all, withBalance, settled }

/// Filters customers by search text (name or contact) and balance status.
/// "Settled" means a zero balance; balances come from the ledger cache, which
/// the services keep equal to the ledger sum (INV-11).
List<Customer> filterCustomers(
  List<Customer> customers, {
  String query = '',
  CustomerFilter filter = CustomerFilter.all,
}) {
  final q = query.trim().toLowerCase();
  return customers.where((c) {
    final matchesQuery =
        q.isEmpty ||
        c.name.toLowerCase().contains(q) ||
        (c.contact?.toLowerCase().contains(q) ?? false);
    final matchesFilter = switch (filter) {
      CustomerFilter.all => true,
      CustomerFilter.withBalance => c.balanceCentavos != 0,
      CustomerFilter.settled => c.balanceCentavos == 0,
    };
    return matchesQuery && matchesFilter;
  }).toList();
}

enum LedgerFilter { all, purchases, payments }

bool ledgerFilterMatches(LedgerFilter filter, LedgerEntryView view) {
  return switch (filter) {
    LedgerFilter.all => true,
    LedgerFilter.purchases => view.isPurchase,
    LedgerFilter.payments => view.isPayment,
  };
}

/// Totals over a set of ledger entries. Purchases are credit charges plus any
/// opening utang; payments are collections (bayad). Returns and adjustments
/// affect the balance but are neither purchases nor payments, so
/// `purchases - payments` need not equal the balance.
class LedgerTotals {
  const LedgerTotals({
    required this.purchasesCentavos,
    required this.paymentsCentavos,
  });

  final int purchasesCentavos;
  final int paymentsCentavos;

  static LedgerTotals of(Iterable<CustomerLedgerData> entries) {
    var purchases = 0;
    var payments = 0;
    for (final e in entries) {
      switch (e.type) {
        case 'CHARGE':
        case 'OPENING_BALANCE':
          purchases += e.amountCentavos;
        case 'PAYMENT':
          payments -= e.amountCentavos;
      }
    }
    return LedgerTotals(
      purchasesCentavos: purchases,
      paymentsCentavos: payments,
    );
  }
}

/// A customer statement for `[startUtc, endUtc)`.
class CustomerStatement {
  const CustomerStatement({
    required this.openingBalanceCentavos,
    required this.closingBalanceCentavos,
    required this.totals,
    required this.entries,
  });

  /// Balance immediately before the period.
  final int openingBalanceCentavos;

  /// Balance at the end of the period.
  final int closingBalanceCentavos;
  final LedgerTotals totals;

  /// Entries in the period, oldest first.
  final List<LedgerEntryView> entries;

  static CustomerStatement build(
    List<LedgerEntryView> all, {
    required DateTime startUtc,
    required DateTime endUtc,
  }) {
    final sorted = [...all]
      ..sort((a, b) => a.entry.occurredAt.compareTo(b.entry.occurredAt));
    var opening = 0;
    final inRange = <LedgerEntryView>[];
    for (final v in sorted) {
      final at = v.entry.occurredAt;
      if (at.isBefore(startUtc)) {
        opening += v.entry.amountCentavos;
      } else if (at.isBefore(endUtc)) {
        inRange.add(v);
      }
    }
    final closing = inRange.fold<int>(
      opening,
      (sum, v) => sum + v.entry.amountCentavos,
    );
    return CustomerStatement(
      openingBalanceCentavos: opening,
      closingBalanceCentavos: closing,
      totals: LedgerTotals.of(inRange.map((v) => v.entry)),
      entries: inRange,
    );
  }
}

/// Live preview for the Record Payment screen. The service still validates
/// and writes the ledger; this only feeds the summary rows.
class PaymentPreview {
  const PaymentPreview({
    required this.previousBalanceCentavos,
    required this.paymentCentavos,
  });

  final int previousBalanceCentavos;
  final int paymentCentavos;

  int get remainingCentavos => previousBalanceCentavos - paymentCentavos;
  bool get exceedsBalance => paymentCentavos > previousBalanceCentavos;
  bool get isValid => paymentCentavos > 0 && !exceedsBalance;
}
