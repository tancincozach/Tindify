import 'dart:io';

import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'app/router/app_router.dart';
import 'core/database/app_database.dart';
import 'core/logging/logging.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  setupLogging();
  final dir = await getApplicationDocumentsDirectory();
  final file = File(p.join(dir.path, 'tindify.sqlite'));
  final db = AppDatabase(NativeDatabase(file), debugChecks: true);
  final hasStore = (await db.currentStore()) != null;
  final notifier = AppRouterNotifier(db, hasStore);
  final router = createRouter(notifier);
  runApp(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: TindifyApp(router: router),
    ),
  );
}
