import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/time/clock.dart';
import '../../cash/data/cash_service.dart';

class ExpensesService {
  ExpensesService(this.db, this.ids, this.clock, this.cash);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;
  final CashService cash;

  Stream<List<ExpenseCategory>> watchCategories() =>
      (db.select(db.expenseCategories)
            ..where((t) => t.archivedAt.isNull())
            ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
          .watch();

  Stream<List<Expense>> watchExpenses() {
    return (db.select(
      db.expenses,
    )..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])).watch();
  }

  Stream<List<ExpenseCategory>> watchAllCategories() {
    return (db.select(db.expenseCategories)..orderBy([
          (t) => OrderingTerm.asc(t.sortOrder),
          (t) => OrderingTerm.asc(t.name),
        ]))
        .watch();
  }

  Future<String> createExpenseCategory(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Category name is required.');
    }
    final existing = await db.select(db.expenseCategories).get();
    final nextOrder = existing.isEmpty
        ? 1
        : existing.map((c) => c.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final now = clock.now().toUtc();
    final id = ids.next();
    try {
      await db
          .into(db.expenseCategories)
          .insert(
            ExpenseCategoriesCompanion.insert(
              id: id,
              name: trimmed,
              sortOrder: Value(nextOrder),
              createdAt: now,
              updatedAt: now,
            ),
          );
      return id;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }

  Future<void> archiveExpenseCategory(String id) async {
    final now = clock.now().toUtc();
    await (db.update(
      db.expenseCategories,
    )..where((t) => t.id.equals(id))).write(
      ExpenseCategoriesCompanion(archivedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<String> recordExpense({
    required String expenseCategoryId,
    required String description,
    required int amountCentavos,
    required String paymentMethodId,
    String? note,
    DateTime? occurredAt,
  }) async {
    if (description.trim().isEmpty) {
      throw const ValidationException('Description is required.');
    }
    if (amountCentavos <= 0) {
      throw const ValidationException('Amount must be greater than zero.');
    }
    final method = await (db.select(
      db.paymentMethods,
    )..where((t) => t.id.equals(paymentMethodId))).getSingleOrNull();
    if (method == null || method.archivedAt != null) {
      throw const ValidationException('Payment method is unavailable.');
    }
    if (method.kind == 'credit') {
      throw const ValidationException('Expenses cannot be paid on credit.');
    }
    final now = (occurredAt ?? clock.now()).toUtc();
    final expenseId = ids.next();
    try {
      return await db.transaction(() async {
        String? sessionId;
        if (method.kind == 'cash') {
          final opened = await cash.ensureOpenSession(now: now);
          sessionId = opened.session.id;
        }
        await db
            .into(db.expenses)
            .insert(
              ExpensesCompanion.insert(
                id: expenseId,
                expenseCategoryId: expenseCategoryId,
                description: description.trim(),
                amountCentavos: amountCentavos,
                paymentMethodId: paymentMethodId,
                cashSessionId: Value(sessionId),
                note: Value(note),
                occurredAt: now,
                createdAt: now,
                updatedAt: now,
              ),
            );
        if (method.kind == 'cash') {
          await db
              .into(db.cashMovements)
              .insert(
                CashMovementsCompanion.insert(
                  id: ids.next(),
                  cashSessionId: sessionId!,
                  type: 'EXPENSE',
                  amountCentavos: -amountCentavos,
                  sourceType: const Value('expense'),
                  sourceId: Value(expenseId),
                  occurredAt: now,
                  createdAt: now,
                ),
              );
        }
        return expenseId;
      });
    } on AppException {
      rethrow;
    } catch (e) {
      throw mapSqliteException(e);
    }
  }

  /// Voiding appends an EXPENSE_VOID movement to the *current* session so
  /// closed sessions stay immutable (INV-14).
  Future<void> voidExpense({
    required String expenseId,
    required String reason,
    DateTime? occurredAt,
  }) async {
    if (reason.trim().isEmpty) {
      throw const ValidationException('A reason is required.');
    }
    final now = (occurredAt ?? clock.now()).toUtc();
    try {
      await db.transaction(() async {
        final expense = await (db.select(
          db.expenses,
        )..where((t) => t.id.equals(expenseId))).getSingleOrNull();
        if (expense == null) {
          throw const ValidationException('Expense not found.');
        }
        if (expense.voidedAt != null) {
          throw const ConflictException('Expense is already voided.');
        }
        await (db.update(
          db.expenses,
        )..where((t) => t.id.equals(expenseId))).write(
          ExpensesCompanion(
            voidedAt: Value(now),
            voidReason: Value(reason.trim()),
            updatedAt: Value(now),
          ),
        );
        final method = await (db.select(
          db.paymentMethods,
        )..where((t) => t.id.equals(expense.paymentMethodId))).getSingle();
        if (method.kind == 'cash') {
          await cash.addMovement(
            type: 'EXPENSE_VOID',
            amountCentavos: expense.amountCentavos,
            sourceType: 'expense',
            sourceId: expenseId,
            note: reason.trim(),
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
}
