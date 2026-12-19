import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/time/clock.dart';

import 'package:logging/logging.dart';

final _log = Logger('cash');

class CashService {
  CashService(this.db, this.ids, this.clock);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;

  Future<CashSession?> openSession() => (db.select(
    db.cashSessions,
  )..where((t) => t.closedAt.isNull())).getSingleOrNull();

  Stream<CashSession?> watchOpenSession() => (db.select(
    db.cashSessions,
  )..where((t) => t.closedAt.isNull())).watchSingleOrNull();

  Future<int> expectedCashCentavos(CashSession session) async {
    final movements = await (db.select(
      db.cashMovements,
    )..where((t) => t.cashSessionId.equals(session.id))).get();
    final sum = movements.fold<int>(0, (a, m) => a + m.amountCentavos);
    return session.openingCashCentavos + sum;
  }

  /// Opens a session automatically if none is open (ADR-0006). Opening cash is
  /// the previous session's counted cash, or zero.
  Future<({CashSession session, bool autoOpened})> ensureOpenSession({
    DateTime? now,
  }) async {
    final existing = await openSession();
    if (existing != null) return (session: existing, autoOpened: false);
    final openedAt = (now ?? clock.now()).toUtc();
    final previous =
        await (db.select(db.cashSessions)
              ..orderBy([(t) => OrderingTerm.desc(t.openedAt)])
              ..limit(1))
            .getSingleOrNull();
    final opening =
        previous?.countedCashCentavos ?? previous?.openingCashCentavos ?? 0;
    final id = ids.next();
    await db
        .into(db.cashSessions)
        .insert(
          CashSessionsCompanion.insert(
            id: id,
            openedAt: openedAt,
            openingCashCentavos: opening < 0 ? 0 : opening,
            createdAt: openedAt,
            updatedAt: openedAt,
          ),
        );
    final session = await (db.select(
      db.cashSessions,
    )..where((t) => t.id.equals(id))).getSingle();
    _log.info('Auto-opened cash session $id with opening $opening');
    return (session: session, autoOpened: true);
  }

  /// Appends a cash movement, auto-opening a session if needed.
  Future<String> addMovement({
    required String type,
    required int amountCentavos,
    String? sourceType,
    String? sourceId,
    String? note,
    DateTime? occurredAt,
  }) async {
    final now = (occurredAt ?? clock.now()).toUtc();
    final opened = await ensureOpenSession(now: now);
    final id = ids.next();
    await db
        .into(db.cashMovements)
        .insert(
          CashMovementsCompanion.insert(
            id: id,
            cashSessionId: opened.session.id,
            type: type,
            amountCentavos: amountCentavos,
            sourceType: Value(sourceType),
            sourceId: Value(sourceId),
            note: Value(note),
            occurredAt: now,
            createdAt: now,
          ),
        );
    return opened.session.id;
  }

  Future<String> cashIn(int amountCentavos, {String? note}) async {
    if (amountCentavos <= 0) {
      throw const ValidationException('Amount must be greater than zero.');
    }
    return addMovement(
      type: 'CASH_IN',
      amountCentavos: amountCentavos,
      note: note,
    );
  }

  Future<String> withdraw(int amountCentavos, String note) async {
    if (amountCentavos <= 0) {
      throw const ValidationException('Amount must be greater than zero.');
    }
    if (note.trim().isEmpty) {
      throw const ValidationException('A note is required for withdrawals.');
    }
    return addMovement(
      type: 'WITHDRAWAL',
      amountCentavos: -amountCentavos,
      note: note.trim(),
    );
  }

  Future<String> adjust(int signedAmountCentavos, String note) async {
    if (signedAmountCentavos == 0) {
      throw const ValidationException('Adjustment cannot be zero.');
    }
    if (note.trim().isEmpty) {
      throw const ValidationException('A note is required for adjustments.');
    }
    return addMovement(
      type: 'ADJUSTMENT',
      amountCentavos: signedAmountCentavos,
      note: note.trim(),
    );
  }

  /// Closes the open session: snapshots expected cash and stores discrepancy.
  Future<CashSession> closeSession({
    required int countedCashCentavos,
    String? note,
  }) async {
    if (countedCashCentavos < 0) {
      throw const ValidationException('Counted cash cannot be negative.');
    }
    final session = await openSession();
    if (session == null) {
      throw const ValidationException('No open cash session.');
    }
    final expected = await expectedCashCentavos(session);
    final now = clock.now().toUtc();
    await (db.update(
      db.cashSessions,
    )..where((t) => t.id.equals(session.id))).write(
      CashSessionsCompanion(
        closedAt: Value(now),
        expectedCashCentavos: Value(expected),
        countedCashCentavos: Value(countedCashCentavos),
        discrepancyCentavos: Value(countedCashCentavos - expected),
        closeNote: Value(note),
        updatedAt: Value(now),
      ),
    );
    return (db.select(
      db.cashSessions,
    )..where((t) => t.id.equals(session.id))).getSingle();
  }
}
