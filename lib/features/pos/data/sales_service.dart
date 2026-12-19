import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/time/clock.dart';
import '../../cash/data/cash_service.dart';
import '../../inventory/domain/cost_pool.dart';
import '../domain/cart_math.dart';

class CheckoutLineRequest {
  const CheckoutLineRequest({
    required this.productUnitId,
    required this.baseQty,
    this.lineDiscountCentavos = 0,
  });
  final String productUnitId;
  final int baseQty;
  final int lineDiscountCentavos;
}

class PaymentAllocationRequest {
  const PaymentAllocationRequest({
    required this.paymentMethodId,
    required this.amountCentavos,
    this.reference,
  });
  final String paymentMethodId;
  final int amountCentavos;
  final String? reference;
}

class CheckoutRequest {
  const CheckoutRequest({
    required this.saleId,
    required this.lines,
    required this.confirmedTotalCentavos,
    required this.payments,
    this.orderDiscountCentavos = 0,
    this.cashTenderedCentavos,
    this.customerId,
    this.note,
    this.occurredAt,
    this.confirmOversell = false,
    this.overrideCreditLimit = false,
  });
  final String saleId;
  final List<CheckoutLineRequest> lines;
  final int orderDiscountCentavos;
  final int confirmedTotalCentavos;
  final List<PaymentAllocationRequest> payments;
  final int? cashTenderedCentavos;
  final String? customerId;
  final String? note;
  final DateTime? occurredAt;

  /// The owner explicitly confirmed overselling.
  final bool confirmOversell;

  /// The owner explicitly confirmed exceeding the customer's credit limit.
  final bool overrideCreditLimit;
}

class CheckoutResult {
  const CheckoutResult({
    required this.saleId,
    required this.receiptNo,
    required this.totalCentavos,
    required this.changeCentavos,
    this.autoOpenedCashSession = false,
  });
  final String saleId;
  final String receiptNo;
  final int totalCentavos;
  final int changeCentavos;
  final bool autoOpenedCashSession;
}

class _LineContext {
  _LineContext({
    required this.product,
    required this.productUnit,
    required this.unitName,
  });
  final Product product;
  final ProductUnit productUnit;
  final String unitName;
}

class SalesService {
  SalesService(this.db, this.ids, this.clock, this.cash);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;
  final CashService cash;

  Future<CheckoutResult?> _existingSale(String saleId) async {
    final sale = await (db.select(
      db.sales,
    )..where((t) => t.id.equals(saleId))).getSingleOrNull();
    if (sale == null) return null;
    return CheckoutResult(
      saleId: sale.id,
      receiptNo: sale.receiptNo,
      totalCentavos: sale.totalCentavos,
      changeCentavos: sale.changeCentavos,
    );
  }

  Future<String> _nextReceiptNo() async {
    final row = await (db.select(
      db.documentSequences,
    )..where((t) => t.name.equals('sale'))).getSingleOrNull();
    final value = row?.nextValue ?? 1;
    if (row == null) {
      await db
          .into(db.documentSequences)
          .insert(
            DocumentSequencesCompanion.insert(
              name: 'sale',
              nextValue: value + 1,
            ),
          );
    } else {
      await (db.update(db.documentSequences)
            ..where((t) => t.name.equals('sale')))
          .write(DocumentSequencesCompanion(nextValue: Value(value + 1)));
    }
    return 'S-${value.toString().padLeft(6, '0')}';
  }

  /// Atomic checkout: validate, recompute prices from DB, write all records.
  /// INV-03, INV-06, INV-07, INV-08, INV-09, INV-12.
  Future<CheckoutResult> checkout(CheckoutRequest request) async {
    if (request.lines.isEmpty) {
      throw const ValidationException('Cart is empty.');
    }
    try {
      return await db.transaction(() async {
        // INV-09 idempotency: retry with same id returns existing sale.
        final existing = await _existingSale(request.saleId);
        if (existing != null) return existing;

        final now = (request.occurredAt ?? clock.now()).toUtc();

        // Re-read prices and product data from the database (INV-07).
        final contexts = <_LineContext>[];
        for (final line in request.lines) {
          final pu = await (db.select(
            db.productUnits,
          )..where((t) => t.id.equals(line.productUnitId))).getSingleOrNull();
          if (pu == null || pu.archivedAt != null) {
            throw const ValidationException('Product unit is unavailable.');
          }
          final product = await (db.select(
            db.products,
          )..where((t) => t.id.equals(pu.productId))).getSingle();
          if (product.archivedAt != null) {
            throw ValidationException('Product "${product.name}" is archived.');
          }
          final unit = await (db.select(
            db.units,
          )..where((t) => t.id.equals(pu.unitId))).getSingle();
          contexts.add(
            _LineContext(
              product: product,
              productUnit: pu,
              unitName: unit.name,
            ),
          );
        }

        final CartPricing pricing;
        try {
          pricing = priceCart(
            lines: [
              for (var i = 0; i < request.lines.length; i++)
                CartLineInput(
                  productUnitId: request.lines[i].productUnitId,
                  unitFactor: contexts[i].productUnit.factor,
                  unitPriceCentavos: contexts[i].productUnit.priceCentavos,
                  baseQty: request.lines[i].baseQty,
                  lineDiscountCentavos: request.lines[i].lineDiscountCentavos,
                  allowsFraction: contexts[i].productUnit.allowsFraction,
                ),
            ],
            orderDiscountCentavos: request.orderDiscountCentavos,
          );
        } on ArgumentError catch (e) {
          throw ValidationException(e.message.toString());
        }

        if (pricing.orderDiscountCentavos > 0 &&
            !await db.boolSetting(
              'pos.allow_order_discount',
              defaultValue: true,
            )) {
          throw const ValidationException('Order discounts are disabled.');
        }
        if (pricing.totalCentavos != request.confirmedTotalCentavos) {
          throw const ConflictException(
            'Prices or total changed. Please review the updated cart.',
          );
        }
        final total = pricing.totalCentavos;

        // Validate payments.
        final methods = <String, PaymentMethod>{};
        var creditAmount = 0;
        var cashAmount = 0;
        var nonCashAmount = 0;
        var paymentSum = 0;
        var creditCount = 0;
        var cashCount = 0;
        if (total > 0 && request.payments.isEmpty) {
          throw const ValidationException('Payments do not cover the total.');
        }
        for (final p in request.payments) {
          if (p.amountCentavos <= 0) {
            throw const ValidationException('Payment amount must be positive.');
          }
          final method = await (db.select(
            db.paymentMethods,
          )..where((t) => t.id.equals(p.paymentMethodId))).getSingleOrNull();
          if (method == null || method.archivedAt != null) {
            throw const ValidationException('Payment method is unavailable.');
          }
          methods[p.paymentMethodId] = method;
          paymentSum += p.amountCentavos;
          if (method.kind == 'credit') {
            creditCount++;
            creditAmount += p.amountCentavos;
          } else if (method.kind == 'cash') {
            cashCount++;
            cashAmount += p.amountCentavos;
          } else {
            nonCashAmount += p.amountCentavos;
          }
        }
        if (paymentSum != total) {
          throw const ValidationException(
            'Payments must equal the sale total.',
          );
        }
        if (creditCount > 1) {
          throw const ValidationException(
            'Only one credit payment is allowed.',
          );
        }
        if (cashCount > 1) {
          throw const ValidationException('Only one cash payment is allowed.');
        }
        if (creditAmount > 0 && request.customerId == null) {
          throw const ValidationException('A customer is required for utang.');
        }
        if (nonCashAmount < 0) {
          throw const ValidationException('Invalid payment allocation.');
        }

        // Credit limit check.
        Customer? customer;
        var newCustomerBalance = 0;
        if (request.customerId != null) {
          customer = await (db.select(
            db.customers,
          )..where((t) => t.id.equals(request.customerId!))).getSingleOrNull();
          if (customer == null || customer.archivedAt != null) {
            throw const ValidationException('Customer is unavailable.');
          }
          newCustomerBalance = customer.balanceCentavos + creditAmount;
          if (creditAmount > 0 &&
              customer.creditLimitCentavos != null &&
              newCustomerBalance > customer.creditLimitCentavos!) {
            if (!request.overrideCreditLimit) {
              throw const BusinessRuleException(
                'credit-limit',
                'This sale exceeds the customer\'s credit limit.',
                requiresConfirmation: true,
              );
            }
            await db
                .into(db.auditEvents)
                .insert(
                  AuditEventsCompanion.insert(
                    id: ids.next(),
                    action: 'customer.credit_limit_override',
                    entityType: const Value('customer'),
                    entityId: Value(customer.id),
                    details: Value(
                      'balance=${customer.balanceCentavos}; charge=$creditAmount; limit=${customer.creditLimitCentavos}',
                    ),
                    occurredAt: now,
                    createdAt: now,
                  ),
                );
          }
        }

        // Cash tendered and change.
        var cashTendered = 0;
        var change = 0;
        if (cashAmount > 0) {
          cashTendered = request.cashTenderedCentavos ?? cashAmount;
          if (cashTendered < cashAmount) {
            throw const ValidationException(
              'Cash tendered is less than the cash due.',
            );
          }
          change = cashTendered - cashAmount;
        }

        // Stock check (INV-06) aggregated per product.
        final allowNegative = await db.boolSetting(
          'inventory.allow_negative_stock',
        );
        final requestedByProduct = <String, int>{};
        for (var i = 0; i < pricing.lines.length; i++) {
          final productId = contexts[i].product.id;
          requestedByProduct[productId] =
              (requestedByProduct[productId] ?? 0) +
              pricing.lines[i].input.baseQty;
        }
        final productPools = <String, CostPool>{};
        final productRefs = <String, Product>{};
        var oversold = false;
        for (var i = 0; i < contexts.length; i++) {
          final p = contexts[i].product;
          productRefs[p.id] = p;
          productPools.putIfAbsent(
            p.id,
            () => CostPool(
              onHandBaseQty: p.onHandBaseQty,
              valueCentavos: p.inventoryValueCentavos,
            ),
          );
        }
        for (final entry in requestedByProduct.entries) {
          final p = productRefs[entry.key]!;
          if (entry.value > p.onHandBaseQty) {
            if (!allowNegative) {
              throw BusinessRuleException(
                'INV-06',
                'Not enough stock for "${p.name}".',
              );
            }
            if (!request.confirmOversell) {
              throw BusinessRuleException(
                'INV-06',
                'Confirm overselling "${p.name}".',
                requiresConfirmation: true,
              );
            }
            oversold = true;
          }
        }

        // Compute costs sequentially per product from the pool.
        final lineCosts = <int>[];
        final linePoolsAfter = <CostPool>[];
        for (var i = 0; i < pricing.lines.length; i++) {
          final ctx = contexts[i];
          final pool = productPools[ctx.product.id]!;
          final out = applyStockOut(
            pool: pool,
            qtyOut: pricing.lines[i].input.baseQty,
            referenceCostCentavos: ctx.product.referenceCostCentavos,
            referenceCostBaseQty: ctx.product.referenceCostBaseQty,
          );
          lineCosts.add(out.costOutCentavos);
          linePoolsAfter.add(out.pool);
          productPools[ctx.product.id] = out.pool;
        }

        // Cash session: auto-open if cash moved.
        String? cashSessionId;
        var autoOpened = false;
        if (cashAmount > 0) {
          final opened = await cash.ensureOpenSession(now: now);
          cashSessionId = opened.session.id;
          autoOpened = opened.autoOpened;
        }

        final receiptNo = await _nextReceiptNo();
        final totalCost = lineCosts.fold<int>(0, (a, b) => a + b);
        await db
            .into(db.sales)
            .insert(
              SalesCompanion.insert(
                id: request.saleId,
                receiptNo: receiptNo,
                customerId: Value(request.customerId),
                cashSessionId: Value(cashSessionId),
                grossCentavos: pricing.grossCentavos,
                lineDiscountCentavos: pricing.lineDiscountCentavos,
                orderDiscountCentavos: pricing.orderDiscountCentavos,
                totalCentavos: total,
                costCentavos: totalCost,
                cashTenderedCentavos: Value(
                  cashAmount > 0 ? cashTendered : null,
                ),
                changeCentavos: Value(change),
                note: Value(request.note),
                occurredAt: now,
                createdAt: now,
              ),
            );

        for (var i = 0; i < pricing.lines.length; i++) {
          final priced = pricing.lines[i];
          final ctx = contexts[i];
          final saleItemId = ids.next();
          await db
              .into(db.saleItems)
              .insert(
                SaleItemsCompanion.insert(
                  id: saleItemId,
                  saleId: request.saleId,
                  lineNo: i + 1,
                  productId: ctx.product.id,
                  productUnitId: ctx.productUnit.id,
                  productName: ctx.product.name,
                  unitName: ctx.unitName,
                  unitFactor: ctx.productUnit.factor,
                  baseQty: priced.input.baseQty,
                  unitPriceCentavos: priced.input.unitPriceCentavos,
                  grossCentavos: priced.grossCentavos,
                  lineDiscountCentavos: priced.input.lineDiscountCentavos,
                  orderDiscountAllocCentavos: priced.orderDiscountAllocCentavos,
                  netCentavos: priced.netCentavos,
                  costCentavos: lineCosts[i],
                  createdAt: now,
                ),
              );
          await db
              .into(db.inventoryMovements)
              .insert(
                InventoryMovementsCompanion.insert(
                  id: ids.next(),
                  productId: ctx.product.id,
                  type: 'SALE',
                  qtyDeltaBase: -priced.input.baseQty,
                  valueDeltaCentavos: -lineCosts[i],
                  onHandAfter: linePoolsAfter[i].onHandBaseQty,
                  valueAfterCentavos: linePoolsAfter[i].valueCentavos,
                  sourceType: const Value('sale_item'),
                  sourceId: Value(saleItemId),
                  occurredAt: now,
                  createdAt: now,
                ),
              );
        }

        // Update product caches once per product.
        for (final entry in productPools.entries) {
          await (db.update(
            db.products,
          )..where((t) => t.id.equals(entry.key))).write(
            ProductsCompanion(
              onHandBaseQty: Value(entry.value.onHandBaseQty),
              inventoryValueCentavos: Value(entry.value.valueCentavos),
              updatedAt: Value(now),
            ),
          );
        }

        for (final p in request.payments) {
          await db
              .into(db.payments)
              .insert(
                PaymentsCompanion.insert(
                  id: ids.next(),
                  saleId: request.saleId,
                  paymentMethodId: p.paymentMethodId,
                  amountCentavos: p.amountCentavos,
                  reference: Value(p.reference),
                  createdAt: now,
                ),
              );
        }

        if (creditAmount > 0) {
          final customerId = customer!.id;
          await db
              .into(db.customerLedger)
              .insert(
                CustomerLedgerCompanion.insert(
                  id: ids.next(),
                  customerId: customerId,
                  type: 'CHARGE',
                  amountCentavos: creditAmount,
                  balanceAfterCentavos: newCustomerBalance,
                  saleId: Value(request.saleId),
                  occurredAt: now,
                  createdAt: now,
                ),
              );
          await (db.update(
            db.customers,
          )..where((t) => t.id.equals(customerId))).write(
            CustomersCompanion(
              balanceCentavos: Value(newCustomerBalance),
              updatedAt: Value(now),
            ),
          );
        }

        if (cashAmount > 0) {
          await db
              .into(db.cashMovements)
              .insert(
                CashMovementsCompanion.insert(
                  id: ids.next(),
                  cashSessionId: cashSessionId!,
                  type: 'SALE',
                  amountCentavos: cashAmount,
                  sourceType: const Value('sale'),
                  sourceId: Value(request.saleId),
                  occurredAt: now,
                  createdAt: now,
                ),
              );
        }

        if (oversold) {
          await db
              .into(db.auditEvents)
              .insert(
                AuditEventsCompanion.insert(
                  id: ids.next(),
                  action: 'sale.oversold',
                  entityType: const Value('sale'),
                  entityId: Value(request.saleId),
                  details: Value('confirmed by owner'),
                  occurredAt: now,
                  createdAt: now,
                ),
              );
        }

        return CheckoutResult(
          saleId: request.saleId,
          receiptNo: receiptNo,
          totalCentavos: total,
          changeCentavos: change,
          autoOpenedCashSession: autoOpened,
        );
      });
    } on AppException {
      rethrow;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }
}
