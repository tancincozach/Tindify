import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/time/clock.dart';
import '../../products/domain/pricing.dart';

/// Store-wide pricing preferences, kept in the existing `app_settings` table.
///
/// The default profit percentage only feeds price *suggestions*. Saving it
/// never touches product prices, product-specific percentages or sales.
class PricingSettingsService {
  PricingSettingsService(this.db, this.ids, this.clock);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;

  static int _decode(String? raw) {
    final bp = int.tryParse(raw ?? '');
    return bp != null && ProfitPercent.isValid(bp)
        ? bp
        : ProfitPercent.defaultBp;
  }

  /// Live default profit percentage in basis points; 3% when unset.
  Stream<int> watchDefaultProfitBp() =>
      (db.select(db.appSettings)
            ..where((t) => t.key.equals(ProfitPercent.settingKey)))
          .watchSingleOrNull()
          .map((row) => _decode(row?.value))
          .distinct();

  Future<int> defaultProfitBp() async =>
      _decode(await db.setting(ProfitPercent.settingKey));

  /// Validates and stores the default, recording an audit event.
  Future<void> setDefaultProfitBp(int bp) async {
    if (!ProfitPercent.isValid(bp)) {
      throw const ValidationException(
        'Profit percentage must be between 0% and 1000%.',
      );
    }
    final now = clock.now().toUtc();
    await db.transaction(() async {
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: ProfitPercent.settingKey,
              value: '$bp',
              updatedAt: now,
            ),
          );
      await db
          .into(db.auditEvents)
          .insert(
            AuditEventsCompanion.insert(
              id: ids.next(),
              action: 'settings.changed',
              entityType: const Value('setting'),
              entityId: const Value(ProfitPercent.settingKey),
              details: Value('$bp'),
              occurredAt: now,
              createdAt: now,
            ),
          );
    });
  }
}
