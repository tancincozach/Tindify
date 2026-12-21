import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'app/localization/locale_preference.dart';
import 'app/theme/theme_preference.dart';
import 'app/providers.dart';
import 'app/router/app_router.dart';
import 'app/theme/app_theme.dart';
import 'core/database/app_database.dart';
import 'core/ids/id_generator.dart';
import 'core/logging/logging.dart';
import 'core/time/clock.dart';
import 'core/widgets/brand.dart';
import 'features/backup/data/backup_service.dart';
import 'features/onboarding/data/intro_store.dart';
import 'features/settings/data/security_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Branded splash while the database opens. It stays up for at least
  // [_minSplash] after its first frame reaches the screen, so the intro
  // motion is actually seen; the database work runs inside that window.
  runApp(const _BootSplash());
  final splashHold = WidgetsBinding.instance.waitUntilFirstFrameRasterized.then(
    (_) => Future<void>.delayed(_minSplash),
  );
  final dir = await getApplicationDocumentsDirectory();
  setupLogging(logDirectory: p.join(dir.path, 'logs'));
  final file = File(p.join(dir.path, 'tindify.sqlite'));
  final receiptImageRoot = p.join(dir.path, 'receipt_images');
  final restored = BackupService.applyPendingRestore(
    file.path,
    receiptImageRootPath: receiptImageRoot,
  );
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
  const introStore = SharedPrefsIntroStore();
  final introCompleted = hasStore || await introStore.isCompleted();
  final notifier = AppRouterNotifier(
    db,
    hasStore,
    initiallyLocked: locked,
    introCompleted: introCompleted,
    introStore: introStore,
  );
  final router = createRouter(notifier);
  final localeCode = await LocalePreference.read();
  final themeCode = await ThemePreference.read();
  await splashHold;
  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        databaseFileProvider.overrideWithValue(file.path),
        receiptImageRootProvider.overrideWithValue(Directory(receiptImageRoot)),
        initialLocaleCodeProvider.overrideWithValue(localeCode),
        initialThemeCodeProvider.overrideWithValue(themeCode),
      ],
      child: TindifyApp(router: router),
    ),
  );
}

/// Long enough for the splash intro (650 ms) plus a moment at rest.
const _minSplash = Duration(milliseconds: 1200);

class _BootSplash extends StatelessWidget {
  const _BootSplash();

  @override
  Widget build(BuildContext context) {
    // Shown before the router and localizations exist, so the tagline is the
    // brand line itself.
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const SplashView(tagline: 'Your Store. Smarter.'),
    );
  }
}
