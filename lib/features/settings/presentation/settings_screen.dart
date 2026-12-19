import 'package:drift/drift.dart' show Value;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/widgets/ui_helpers.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool? _allowNegative;

  Future<void> _load() async {
    final value = await ref
        .read(databaseProvider)
        .boolSetting('inventory.allow_negative_stock');
    if (mounted) setState(() => _allowNegative = value);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _toggleNegative(bool value) async {
    final db = ref.read(databaseProvider);
    final clock = ref.read(clockProvider);
    final ids = ref.read(idGeneratorProvider);
    final now = clock.now().toUtc();
    await db.transaction(() async {
      const key = 'inventory.allow_negative_stock';
      await db.setSetting(key, value ? 'true' : 'false');
      await db
          .into(db.auditEvents)
          .insert(
            AuditEventsCompanion.insert(
              id: ids.next(),
              action: 'settings.changed',
              entityType: const Value('setting'),
              entityId: const Value(key),
              details: Value(value ? 'true' : 'false'),
              occurredAt: now,
              createdAt: now,
            ),
          );
    });
    setState(() => _allowNegative = value);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListView(
        children: [
          if (_allowNegative != null)
            SwitchListTile(
              title: Text(l.allowNegativeStock),
              subtitle: Text(l.allowNegativeStockHint),
              value: _allowNegative!,
              onChanged: (v) async {
                final ok = await showConfirmDialog(
                  context,
                  title: l.allowNegativeStock,
                  message: l.allowNegativeStockHint,
                );
                if (ok) await _toggleNegative(v);
              },
            ),
          ListTile(
            leading: const Icon(Icons.backup),
            title: Text(l.backup),
            subtitle: Text(l.backupNotImplemented),
          ),
        ],
      ),
    );
  }
}
