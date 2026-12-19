import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/time/clock.dart';

class OnboardingService {
  OnboardingService(this.db, this.ids, this.clock);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;

  /// Atomically writes the store and opens the first cash session.
  Future<String> completeOnboarding({
    required String name,
    required String ownerName,
    String? address,
    required int openingCashCentavos,
    required int defaultLowStockBaseQty,
  }) async {
    final trimmedName = name.trim();
    final trimmedOwner = ownerName.trim();
    if (trimmedName.isEmpty) {
      throw const ValidationException('Store name is required.');
    }
    if (trimmedOwner.isEmpty) {
      throw const ValidationException('Owner name is required.');
    }
    if (trimmedName.length > 120 || trimmedOwner.length > 120) {
      throw const ValidationException('Name is too long.');
    }
    if (openingCashCentavos < 0) {
      throw const ValidationException('Opening cash cannot be negative.');
    }
    if (defaultLowStockBaseQty < 0) {
      throw const ValidationException(
        'Low-stock threshold cannot be negative.',
      );
    }
    final now = clock.now().toUtc();
    final storeId = ids.next();
    return db.transaction(() async {
      final existing = await db.currentStore();
      if (existing != null) {
        throw const ConflictException('Store is already set up.');
      }
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: trimmedName,
              ownerName: trimmedOwner,
              address: Value(
                (address ?? '').trim().isEmpty ? null : address!.trim(),
              ),
              defaultLowStockBaseQty: defaultLowStockBaseQty,
              onboardedAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.cashSessions)
          .insert(
            CashSessionsCompanion.insert(
              id: ids.next(),
              openedAt: now,
              openingCashCentavos: openingCashCentavos,
              createdAt: now,
              updatedAt: now,
            ),
          );
      return storeId;
    });
  }
}
