import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/money/money.dart';
import '../../../core/time/clock.dart';
import '../../cash/data/cash_service.dart';
import '../../inventory/domain/cost_pool.dart';

class ReturnLineRequest {
  const ReturnLineRequest({
    required this.saleItemId,
    required this.baseQty,
    required this.disposition,
  });
  final String saleItemId;
  final int baseQty;

  /// RESTOCK or DISCARD.
  final String disposition;
}

class ReturnResult {
  const ReturnResult({
    required this.returnId,
    required this.returnNo,
    required this.refundTotalCentavos,
    required this.creditAppliedCentavos,
    required this.remainderCentavos,
  });
  final String returnId;
  final String returnNo;
  final int refundTotalCentavos;
  final int creditAppliedCentavos;
  final int remainderCentavos;
}

class SalesReturnService {
  SalesReturnService(this.db, this.ids, this.clock, this.cash);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;
  final CashService cash;

  Future<String> _nextReturnNo() async {
    final row = await (db.select(
      db.documentSequences,
    )..where((t) => t.name.equals('sale_return'))).getSingleOrNull();
    final value = row?.nextValue ?? 1;
    if (row == null) {
      await db
          .into(db.documentSequences)
          .insert(
            DocumentSequencesCompanion.insert(
              name: 'sale_return',
              nextValue: value + 1,
            ),
          );
    } else {
      await (db.update(db.documentSequences)
            ..where((t) => t.name.equals('sale_return')))
          .write(DocumentSequencesCompanion(nextValue: Value(value + 1)));
    }
    return 'R-${value.toString().padLeft(6, '0')}';
  }

  /// Full return transaction (INV-03, INV-15). The id is the idempotency key.
  Future<ReturnResult> createReturn({
    required String returnId,
    required String saleId,
    required String reason,
    required List<ReturnLineRequest> lines,
    String? refundPaymentMethodId,
    DateTime? occurredAt,
  }) async {
    if (reason.trim().isEmpty) {
      throw const ValidationException('A reason is required for returns.');
    }
    if (lines.isEmpty) {
      throw const ValidationException('Select at least one item to return.');
    }
    try {
      return await db.transaction(() async {
        final existing = await (db.select(
          db.saleReturns,
        )..where((t) => t.id.equals(returnId))).getSingleOrNull();
        if (existing != null) {
          final remainder =
              existing.refundTotalCentavos - existing.creditAppliedCentavos;
          return ReturnResult(
            returnId: existing.id,
            returnNo: existing.returnNo,
            refundTotalCentavos: existing.refundTotalCentavos,
            creditAppliedCentavos: existing.creditAppliedCentavos,
            remainderCentavos: remainder,
          );
        }

        final sale = await (db.select(
          db.sales,
        )..where((t) => t.id.equals(saleId))).getSingleOrNull();
        if (sale == null) {
          throw const ValidationException('Sale not found.');
        }
        final now = (occurredAt ?? clock.now()).toUtc();

        // Compute cumulative returned quantities and allocations per line.
        final computed =
            <
              ({
                SaleItem item,
                int baseQty,
                String disposition,
                int refund,
                int costBack,
              })
            >[];
        var totalRefund = 0;
        final previousByItem = <String, int>{};
        for (final line in lines) {
          if (line.baseQty <= 0) {
            throw const ValidationException(
              'Return quantity must be positive.',
            );
          }
          if (line.disposition != 'RESTOCK' && line.disposition != 'DISCARD') {
            throw const ValidationException('Invalid disposition.');
          }
          final item =
              await (db.select(db.saleItems)..where(
                    (t) =>
                        t.id.equals(line.saleItemId) & t.saleId.equals(saleId),
                  ))
                  .getSingleOrNull();
          if (item == null) {
            throw const ValidationException(
              'Sale item not found on this sale.',
            );
          }
          final prev =
              previousByItem[item.id] ??
              (await (db.select(
                db.saleReturnItems,
              )..where((t) => t.saleItemId.equals(item.id))).get()).fold<int>(
                0,
                (a, r) => a + r.baseQty,
              );
          if (prev + line.baseQty > item.baseQty) {
            throw const BusinessRuleException(
              'INV-15',
              'Returned quantity exceeds the quantity sold.',
            );
          }
          final newReturned = prev + line.baseQty;
          final refundShare =
              roundHalfAwayFromZero(
                item.netCentavos * newReturned,
                item.baseQty,
              ) -
              roundHalfAwayFromZero(item.netCentavos * prev, item.baseQty);
          final costShare =
              roundHalfAwayFromZero(
                item.costCentavos * newReturned,
                item.baseQty,
              ) -
              roundHalfAwayFromZero(item.costCentavos * prev, item.baseQty);
          previousByItem[item.id] = newReturned;
          totalRefund += refundShare;
          computed.add((
            item: item,
            baseQty: line.baseQty,
            disposition: line.disposition,
            refund: refundShare,
            costBack: costShare,
          ));
        }

        // Credit first: reduce remaining credit portion of this sale, capped by
        // the customer's current balance.
        var creditApplied = 0;
        Customer? customer;
        if (sale.customerId != null) {
          customer = await (db.select(
            db.customers,
          )..where((t) => t.id.equals(sale.customerId!))).getSingleOrNull();
          if (customer != null) {
            final payments = await (db.select(
              db.payments,
            )..where((t) => t.saleId.equals(saleId))).get();
            var saleCredit = 0;
            for (final p in payments) {
              final method =
                  await (db.select(db.paymentMethods)
                        ..where((t) => t.id.equals(p.paymentMethodId)))
                      .getSingleOrNull();
              if (method?.kind == 'credit') saleCredit += p.amountCentavos;
            }
            final priorReturns = await (db.select(
              db.saleReturns,
            )..where((t) => t.saleId.equals(saleId))).get();
            final creditAlreadyApplied = priorReturns.fold<int>(
              0,
              (a, r) => a + r.creditAppliedCentavos,
            );
            final remainingCredit = saleCredit - creditAlreadyApplied;
            final balance = customer.balanceCentavos;
            var applicable = totalRefund;
            if (remainingCredit < applicable) applicable = remainingCredit;
            if (balance < applicable) applicable = balance;
            if (applicable < 0) applicable = 0;
            creditApplied = applicable;
          }
        }
        final remainder = totalRefund - creditApplied;

        PaymentMethod? refundMethod;
        if (remainder > 0) {
          if (refundPaymentMethodId == null) {
            throw const ValidationException(
              'Choose a refund method for the remaining amount.',
            );
          }
          refundMethod =
              await (db.select(db.paymentMethods)
                    ..where((t) => t.id.equals(refundPaymentMethodId)))
                  .getSingleOrNull();
          if (refundMethod == null ||
              refundMethod.archivedAt != null ||
              refundMethod.kind == 'credit') {
            throw const ValidationException('Refund method is invalid.');
          }
        }

        String? cashSessionId;
        if (remainder > 0 && refundMethod!.kind == 'cash') {
          final opened = await cash.ensureOpenSession(now: now);
          cashSessionId = opened.session.id;
        }

        final returnNo = await _nextReturnNo();
        await db
            .into(db.saleReturns)
            .insert(
              SaleReturnsCompanion.insert(
                id: returnId,
                saleId: saleId,
                returnNo: returnNo,
                refundTotalCentavos: totalRefund,
                creditAppliedCentavos: creditApplied,
                refundPaymentMethodId: Value(refundMethod?.id),
                cashSessionId: Value(cashSessionId),
                reason: reason.trim(),
                occurredAt: now,
                createdAt: now,
              ),
            );

        for (final c in computed) {
          final returnItemId = ids.next();
          await db
              .into(db.saleReturnItems)
              .insert(
                SaleReturnItemsCompanion.insert(
                  id: returnItemId,
                  saleReturnId: returnId,
                  saleItemId: c.item.id,
                  baseQty: c.baseQty,
                  refundCentavos: c.refund,
                  costBackCentavos: c.costBack,
                  disposition: c.disposition,
                  createdAt: now,
                ),
              );
          if (c.disposition == 'RESTOCK') {
            final product = await (db.select(
              db.products,
            )..where((t) => t.id.equals(c.item.productId))).getSingle();
            final pool = CostPool(
              onHandBaseQty: product.onHandBaseQty,
              valueCentavos: product.inventoryValueCentavos,
            );
            final result = applyStockIn(
              pool: pool,
              qtyIn: c.baseQty,
              costInCentavos: c.costBack,
              referenceCostCentavos: product.referenceCostCentavos,
              referenceCostBaseQty: product.referenceCostBaseQty,
            );
            await db
                .into(db.inventoryMovements)
                .insert(
                  InventoryMovementsCompanion.insert(
                    id: ids.next(),
                    productId: product.id,
                    type: 'SALE_RETURN',
                    qtyDeltaBase: c.baseQty,
                    valueDeltaCentavos: result.valueDeltaCentavos,
                    costVarianceCentavos: Value(result.costVarianceCentavos),
                    onHandAfter: result.pool.onHandBaseQty,
                    valueAfterCentavos: result.pool.valueCentavos,
                    sourceType: const Value('sale_return_item'),
                    sourceId: Value(returnItemId),
                    occurredAt: now,
                    createdAt: now,
                  ),
                );
            await (db.update(
              db.products,
            )..where((t) => t.id.equals(product.id))).write(
              ProductsCompanion(
                onHandBaseQty: Value(result.pool.onHandBaseQty),
                inventoryValueCentavos: Value(result.pool.valueCentavos),
                updatedAt: Value(now),
              ),
            );
          }
        }

        final resolvedCustomer = customer;
        if (creditApplied > 0 && resolvedCustomer != null) {
          final newBalance = resolvedCustomer.balanceCentavos - creditApplied;
          await db
              .into(db.customerLedger)
              .insert(
                CustomerLedgerCompanion.insert(
                  id: ids.next(),
                  customerId: resolvedCustomer.id,
                  type: 'RETURN',
                  amountCentavos: -creditApplied,
                  balanceAfterCentavos: newBalance,
                  saleId: Value(saleId),
                  saleReturnId: Value(returnId),
                  occurredAt: now,
                  createdAt: now,
                ),
              );
          await (db.update(
            db.customers,
          )..where((t) => t.id.equals(resolvedCustomer.id))).write(
            CustomersCompanion(
              balanceCentavos: Value(newBalance),
              updatedAt: Value(now),
            ),
          );
        }

        if (remainder > 0 && refundMethod!.kind == 'cash') {
          await db
              .into(db.cashMovements)
              .insert(
                CashMovementsCompanion.insert(
                  id: ids.next(),
                  cashSessionId: cashSessionId!,
                  type: 'REFUND',
                  amountCentavos: -remainder,
                  sourceType: const Value('sale_return'),
                  sourceId: Value(returnId),
                  occurredAt: now,
                  createdAt: now,
                ),
              );
        }

        return ReturnResult(
          returnId: returnId,
          returnNo: returnNo,
          refundTotalCentavos: totalRefund,
          creditAppliedCentavos: creditApplied,
          remainderCentavos: remainder,
        );
      });
    } on AppException {
      rethrow;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }

  Future<int> returnedQtyForSaleItem(String saleItemId) async {
    final rows = await (db.select(
      db.saleReturnItems,
    )..where((t) => t.saleItemId.equals(saleItemId))).get();
    return rows.fold<int>(0, (a, r) => a + r.baseQty);
  }
}
