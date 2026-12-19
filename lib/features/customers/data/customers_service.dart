import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/time/clock.dart';
import '../../cash/data/cash_service.dart';
import '../domain/customer_ledger_view.dart';

class CustomersService {
  CustomersService(this.db, this.ids, this.clock, this.cash);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;
  final CashService cash;

  Stream<List<Customer>> watchCustomers({bool includeArchived = false}) {
    final q = db.select(db.customers)
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    if (!includeArchived) q.where((t) => t.archivedAt.isNull());
    return q.watch();
  }

  Stream<List<CustomerLedgerData>> watchLedger(String customerId) {
    return (db.select(db.customerLedger)
          ..where((t) => t.customerId.equals(customerId))
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .watch();
  }

  Stream<Customer?> watchCustomer(String id) {
    return (db.select(
      db.customers,
    )..where((t) => t.id.equals(id))).watchSingleOrNull();
  }

  /// Ledger entries, newest first, with the receipt and first item names of a
  /// credit purchase and the method name of a payment. Read-only.
  Stream<List<LedgerEntryView>> watchLedgerEntries(String customerId) {
    return db
        .customSelect(
          '''
SELECT l.*, s.receipt_no AS receipt_no, pm.name AS method_name,
       (SELECT COUNT(*) FROM sale_items si WHERE si.sale_id = l.sale_id)
         AS item_count,
       (SELECT GROUP_CONCAT(product_name, '|') FROM (
          SELECT si.product_name FROM sale_items si
          WHERE si.sale_id = l.sale_id ORDER BY si.line_no LIMIT 3))
         AS item_names
FROM customer_ledger l
LEFT JOIN sales s ON s.id = l.sale_id
LEFT JOIN payment_methods pm ON pm.id = l.payment_method_id
WHERE l.customer_id = ?
ORDER BY l.occurred_at DESC, l.id DESC
''',
          variables: [Variable.withString(customerId)],
          readsFrom: {
            db.customerLedger,
            db.sales,
            db.saleItems,
            db.paymentMethods,
          },
        )
        .watch()
        .map(
          (rows) => rows.map((row) {
            final names = row.data['item_names'] as String?;
            return LedgerEntryView(
              entry: db.customerLedger.map(row.data),
              receiptNo: row.data['receipt_no'] as String?,
              itemCount: row.read<int>('item_count'),
              itemNames: names == null || names.isEmpty
                  ? const []
                  : names.split('|'),
              paymentMethodName: row.data['method_name'] as String?,
            );
          }).toList(),
        );
  }

  /// Active payment methods in display order. [forCollection] excludes the
  /// `credit` kind, which can't settle utang.
  Future<List<PaymentMethod>> paymentMethods({
    bool forCollection = false,
  }) async {
    final q = db.select(db.paymentMethods)
      ..where((t) => t.archivedAt.isNull())
      ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]);
    final methods = await q.get();
    return forCollection
        ? methods.where((m) => m.kind != 'credit').toList()
        : methods;
  }

  Future<String> createCustomer({
    required String name,
    String? contact,
    String? notes,
    int? creditLimitCentavos,
    int openingBalanceCentavos = 0,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Customer name is required.');
    }
    if (creditLimitCentavos != null && creditLimitCentavos < 0) {
      throw const ValidationException('Credit limit cannot be negative.');
    }
    if (openingBalanceCentavos < 0) {
      throw const ValidationException('Opening balance cannot be negative.');
    }
    final now = clock.now().toUtc();
    final id = ids.next();
    try {
      await db.transaction(() async {
        await db
            .into(db.customers)
            .insert(
              CustomersCompanion.insert(
                id: id,
                name: trimmed,
                contact: Value(
                  contact?.trim().isEmpty ?? true ? null : contact!.trim(),
                ),
                notes: Value(notes),
                creditLimitCentavos: Value(creditLimitCentavos),
                balanceCentavos: Value(openingBalanceCentavos),
                createdAt: now,
                updatedAt: now,
              ),
            );
        if (openingBalanceCentavos > 0) {
          await db
              .into(db.customerLedger)
              .insert(
                CustomerLedgerCompanion.insert(
                  id: ids.next(),
                  customerId: id,
                  type: 'OPENING_BALANCE',
                  amountCentavos: openingBalanceCentavos,
                  balanceAfterCentavos: openingBalanceCentavos,
                  occurredAt: now,
                  createdAt: now,
                ),
              );
        }
      });
      return id;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }

  Future<void> updateCustomer(
    String id, {
    required String name,
    String? contact,
    String? notes,
    int? creditLimitCentavos,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Customer name is required.');
    }
    if (creditLimitCentavos != null && creditLimitCentavos < 0) {
      throw const ValidationException('Credit limit cannot be negative.');
    }
    final now = clock.now().toUtc();
    await (db.update(db.customers)..where((t) => t.id.equals(id))).write(
      CustomersCompanion(
        name: Value(trimmed),
        contact: Value(contact),
        notes: Value(notes),
        creditLimitCentavos: Value(creditLimitCentavos),
        updatedAt: Value(now),
      ),
    );
  }

  /// Archiving is blocked while the customer owes a balance.
  Future<void> archiveCustomer(String id) async {
    final customer = await (db.select(
      db.customers,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (customer == null) {
      throw const ValidationException('Customer not found.');
    }
    if (customer.balanceCentavos != 0) {
      throw const BusinessRuleException(
        'INV-17',
        'Cannot archive a customer with an outstanding balance.',
      );
    }
    final now = clock.now().toUtc();
    await db.transaction(() async {
      await (db.update(db.customers)..where((t) => t.id.equals(id))).write(
        CustomersCompanion(archivedAt: Value(now), updatedAt: Value(now)),
      );
      await db
          .into(db.auditEvents)
          .insert(
            AuditEventsCompanion.insert(
              id: ids.next(),
              action: 'customer.archived',
              entityType: const Value('customer'),
              entityId: Value(id),
              occurredAt: now,
              createdAt: now,
            ),
          );
    });
  }

  /// Rebuilds customer balance caches from customer_ledger (INV-11).
  Future<void> rebuildBalances() async {
    await db.transaction(() async {
      final customers = await db.select(db.customers).get();
      for (final customer in customers) {
        final ledger = await (db.select(
          db.customerLedger,
        )..where((t) => t.customerId.equals(customer.id))).get();
        final balance = ledger.fold<int>(0, (a, l) => a + l.amountCentavos);
        if (customer.balanceCentavos != balance) {
          await (db.update(
            db.customers,
          )..where((t) => t.id.equals(customer.id))).write(
            CustomersCompanion(
              balanceCentavos: Value(balance),
              updatedAt: Value(clock.now().toUtc()),
            ),
          );
        }
      }
    });
  }

  /// Collect payment (bayad). INV-11 balance cache updated in the same txn.
  Future<void> collectPayment({
    required String customerId,
    required int amountCentavos,
    required String paymentMethodId,
    String? note,
    DateTime? occurredAt,
  }) async {
    if (amountCentavos <= 0) {
      throw const ValidationException('Amount must be greater than zero.');
    }
    final method = await (db.select(
      db.paymentMethods,
    )..where((t) => t.id.equals(paymentMethodId))).getSingleOrNull();
    if (method == null ||
        method.archivedAt != null ||
        method.kind == 'credit') {
      throw const ValidationException('Invalid payment method.');
    }
    final now = (occurredAt ?? clock.now()).toUtc();
    try {
      await db.transaction(() async {
        final customer = await (db.select(
          db.customers,
        )..where((t) => t.id.equals(customerId))).getSingleOrNull();
        if (customer == null || customer.archivedAt != null) {
          throw const ValidationException('Customer is unavailable.');
        }
        if (amountCentavos > customer.balanceCentavos) {
          throw const BusinessRuleException(
            'INV-11',
            'Payment cannot exceed the outstanding balance.',
          );
        }
        final newBalance = customer.balanceCentavos - amountCentavos;
        final ledgerId = ids.next();
        await db
            .into(db.customerLedger)
            .insert(
              CustomerLedgerCompanion.insert(
                id: ledgerId,
                customerId: customerId,
                type: 'PAYMENT',
                amountCentavos: -amountCentavos,
                balanceAfterCentavos: newBalance,
                paymentMethodId: Value(paymentMethodId),
                note: Value(note),
                occurredAt: now,
                createdAt: now,
              ),
            );
        await (db.update(
          db.customers,
        )..where((t) => t.id.equals(customerId))).write(
          CustomersCompanion(
            balanceCentavos: Value(newBalance),
            updatedAt: Value(now),
          ),
        );
        if (method.kind == 'cash') {
          await cash.addMovement(
            type: 'COLLECTION',
            amountCentavos: amountCentavos,
            sourceType: 'customer_ledger',
            sourceId: ledgerId,
            occurredAt: now,
          );
        }
      });
    } on AppException {
      rethrow;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }

  /// Adjustment needs a reason and is never edited later.
  Future<void> adjustBalance({
    required String customerId,
    required int amountCentavos,
    required String note,
    DateTime? occurredAt,
  }) async {
    if (amountCentavos == 0) {
      throw const ValidationException('Adjustment cannot be zero.');
    }
    if (note.trim().isEmpty) {
      throw const ValidationException('A reason is required for adjustments.');
    }
    final now = (occurredAt ?? clock.now()).toUtc();
    try {
      await db.transaction(() async {
        final customer = await (db.select(
          db.customers,
        )..where((t) => t.id.equals(customerId))).getSingleOrNull();
        if (customer == null) {
          throw const ValidationException('Customer not found.');
        }
        final newBalance = customer.balanceCentavos + amountCentavos;
        await db
            .into(db.customerLedger)
            .insert(
              CustomerLedgerCompanion.insert(
                id: ids.next(),
                customerId: customerId,
                type: 'ADJUSTMENT',
                amountCentavos: amountCentavos,
                balanceAfterCentavos: newBalance,
                note: Value(note.trim()),
                occurredAt: now,
                createdAt: now,
              ),
            );
        await (db.update(
          db.customers,
        )..where((t) => t.id.equals(customerId))).write(
          CustomersCompanion(
            balanceCentavos: Value(newBalance),
            updatedAt: Value(now),
          ),
        );
      });
    } on AppException {
      rethrow;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }
}
