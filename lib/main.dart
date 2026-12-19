import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'app/router/app_router.dart';
import 'core/database/app_database.dart';
import 'core/ids/id_generator.dart';
import 'core/logging/logging.dart';
import 'core/time/clock.dart';
import 'features/backup/data/backup_service.dart';
import 'features/settings/data/security_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationDocumentsDirectory();
  setupLogging(logDirectory: p.join(dir.path, 'logs'));
  final file = File(p.join(dir.path, 'tindify.sqlite'));
  final restored = BackupService.applyPendingRestore(file.path);
  final db = AppDatabase(NativeDatabase(file), debugChecks: true);
  if (restored) {
    final now = DateTime.now().toUtc();
    await db
        .into(db.auditEvents)
        .insert(
          AuditEventsCompanion.insert(
            id: const UuidV7Generator().next(),
            action: 'backup.restored',
            occurredAt: now,
            createdAt: now,
          ),
        );
  }
  final hasStore = (await db.currentStore()) != null;
  final security = SecurityService(
    db,
    const UuidV7Generator(),
    const SystemClock(),
    const FlutterSecureSecretStore(),
  );
  final locked = hasStore && await security.isPinEnabled();
  final notifier = AppRouterNotifier(db, hasStore, initiallyLocked: locked);
  final router = createRouter(notifier);
  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        databaseFileProvider.overrideWithValue(file.path),
      ],
      child: TindifyApp(router: router),
    ),
  );
}
