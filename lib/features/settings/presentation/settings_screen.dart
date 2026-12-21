import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/localization/locale_preference.dart';
import '../../../app/theme/theme_preference.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/pin_gate.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../../products/domain/pricing.dart';
import '../../products/presentation/pricing_widgets.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool? _allowNegative;
  bool? _pinEnabled;

  Future<void> _load() async {
    final db = ref.read(databaseProvider);
    final value = await db.boolSetting('inventory.allow_negative_stock');
    final pin = await ref.read(securityServiceProvider).isPinEnabled();
    if (mounted) {
      setState(() {
        _allowNegative = value;
        _pinEnabled = pin;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _toggleNegative(bool value) async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.allowNegativeStock,
      message: l.allowNegativeStockHint,
    );
    if (!ok || !mounted) return;
    if (!await requirePinIfEnabled(context, ref)) return;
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
    if (mounted) setState(() => _allowNegative = value);
  }

  Future<void> _exportBackup() async {
    final l = AppLocalizations.of(context);
    try {
      final bytes = await ref.read(backupServiceProvider).exportBackupBytes();
      final stamp = DateTime.now().toUtc().toIso8601String().split('T').first;
      final saved = await FilePicker.saveFile(
        dialogTitle: l.exportBackup,
        fileName: 'tindify-backup-$stamp.tindify-backup',
        bytes: bytes,
      );
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.exportBackupDone)));
      }
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } catch (_) {
      if (mounted) {
        showErrorSnack(context, const StorageException('Backup failed.'));
      }
    }
  }

  Future<void> _exportCsv() async {
    final l = AppLocalizations.of(context);
    try {
      final bytes = await ref.read(csvExportServiceProvider).exportZipBytes();
      final stamp = DateTime.now().toUtc().toIso8601String().split('T').first;
      final saved = await FilePicker.saveFile(
        dialogTitle: l.exportCsv,
        fileName: 'tindify-export-$stamp.zip',
        mimeType: 'application/zip',
        bytes: bytes,
      );
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.exportCsvDone)));
      }
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } catch (_) {
      if (mounted) {
        showErrorSnack(context, const StorageException('Export failed.'));
      }
    }
  }

  Future<void> _restoreBackup() async {
    final l = AppLocalizations.of(context);
    try {
      final file = await FilePicker.pickFile();
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final backup = await ref
          .read(backupServiceProvider)
          .validateBackupBytes(bytes);
      if (!mounted) return;
      final ok = await showConfirmDialog(
        context,
        title: l.restoreConfirmTitle,
        message: l.restoreConfirmMessage(
          backup.manifest.storeName,
          backup.manifest.createdAt.split('T').first,
        ),
      );
      if (!ok || !mounted) return;
      if (!await requirePinIfEnabled(context, ref)) return;
      final dbPath = ref.read(databaseFileProvider);
      final backupDir = p.join(File(dbPath).parent.path, 'backups');
      await ref
          .read(backupServiceProvider)
          .stageRestore(backup, appBackupDir: backupDir);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.restoreStaged)));
      }
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } on FormatException {
      if (mounted) {
        showErrorSnack(context, ValidationException(l.restoreInvalid));
      }
    } catch (_) {
      if (mounted) {
        showErrorSnack(context, ValidationException(l.restoreInvalid));
      }
    }
  }

  Future<void> _rebuildCaches() async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.rebuildCaches,
      message: l.rebuildCachesHint,
    );
    if (!ok || !mounted) return;
    await ref.read(inventoryServiceProvider).rebuildInventoryCaches();
    await ref.read(customersServiceProvider).rebuildBalances();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.rebuildDone)));
    }
  }

  Future<void> _setPin() async {
    final l = AppLocalizations.of(context);
    final pin = TextEditingController();
    final confirm = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.pinSetup),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.pinHint),
            const SizedBox(height: 8),
            TextField(
              controller: pin,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(labelText: l.pin),
            ),
            TextField(
              controller: confirm,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(labelText: l.confirmPin),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.save),
          ),
        ],
      ),
    );
    final pinValue = pin.text;
    final confirmValue = confirm.text;
    disposeControllersLater([pin, confirm]);
    if (ok != true || !mounted) return;
    if (pinValue != confirmValue) {
      showErrorSnack(context, ValidationException(l.pinMismatch));
      return;
    }
    try {
      await ref.read(securityServiceProvider).setPin(pinValue);
      setState(() => _pinEnabled = true);
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  Future<void> _disablePin() async {
    final l = AppLocalizations.of(context);
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.pinDisable),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: InputDecoration(labelText: l.enterPin),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.ok),
          ),
        ],
      ),
    );
    final pin = controller.text;
    disposeControllersLater([controller]);
    if (ok != true || !mounted) return;
    try {
      await ref.read(securityServiceProvider).disablePin(pin);
      setState(() => _pinEnabled = false);
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.settings)),
      body: ListView(
        children: [
          const _LanguageTile(),
          const _AppearanceTile(),
          const Divider(),
          const _PricingSection(),
          const Divider(),
          if (_allowNegative != null)
            SwitchListTile(
              title: Text(l.allowNegativeStock),
              subtitle: Text(l.allowNegativeStockHint),
              value: _allowNegative!,
              onChanged: _toggleNegative,
            ),
          if (_pinEnabled != null)
            ListTile(
              leading: const Icon(Icons.lock),
              title: Text(_pinEnabled! ? l.pinEnabled : l.pinDisabled),
              subtitle: Text(l.pinHint),
              trailing: TextButton(
                onPressed: _pinEnabled! ? _disablePin : _setPin,
                child: Text(_pinEnabled! ? l.pinDisable : l.pinSetup),
              ),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.file_upload),
            title: Text(l.exportBackup),
            subtitle: Text(l.backupPrivateWarning),
            onTap: _exportBackup,
          ),
          ListTile(
            leading: const Icon(Icons.table_view),
            title: Text(l.exportCsv),
            onTap: _exportCsv,
          ),
          ListTile(
            leading: const Icon(Icons.build_outlined),
            title: Text(l.rebuildCaches),
            subtitle: Text(l.rebuildCachesHint),
            onTap: _rebuildCaches,
          ),
          ListTile(
            leading: const Icon(Icons.file_download),
            title: Text(l.restoreBackup),
            onTap: _restoreBackup,
          ),
        ],
      ),
    );
  }
}

/// Settings → Pricing & Profit Settings: the store-wide default profit
/// percentage with a live worked example. Saving only changes future price
/// suggestions; existing prices and sales are never modified.
class _PricingSection extends ConsumerStatefulWidget {
  const _PricingSection();

  @override
  ConsumerState<_PricingSection> createState() => _PricingSectionState();
}

class _PricingSectionState extends ConsumerState<_PricingSection> {
  final _percent = TextEditingController();
  ProfitPercentParse _parsed = const ProfitPercentParse.fail(
    ProfitPercentError.empty,
  );
  int? _savedBp;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<int>>(defaultProfitBpProvider, (prev, next) {
      final bp = next.value;
      if (bp == null) return;
      final firstLoad = _savedBp == null;
      setState(() => _savedBp = bp);
      // Fill the field once; never clobber what the owner is typing.
      if (firstLoad) _setText(ProfitPercent.format(bp));
    }, fireImmediately: true);
  }

  void _setText(String text) {
    _percent.text = text;
    _parsed = parseProfitPercent(text);
  }

  @override
  void dispose() {
    _percent.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final bp = _parsed.bp;
    if (bp == null) return;
    final l = AppLocalizations.of(context);
    setState(() => _saving = true);
    try {
      await ref.read(pricingSettingsServiceProvider).setDefaultProfitBp(bp);
      if (!mounted) return;
      setState(() => _savedBp = bp);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.profitSaved)));
    } on AppException catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final loaded = _savedBp != null;
    final canSave =
        loaded && !_saving && _parsed.isValid && _parsed.bp != _savedBp;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Spacing.md, 0, Spacing.md, Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(l.pricingSection),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.defaultProfitPercent, style: text.titleSmall),
                const SizedBox(height: Spacing.xxs),
                Text(
                  l.defaultProfitHint,
                  style: text.bodySmall?.copyWith(
                    color: TindifyColors.textSecondary,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                TextField(
                  key: const ValueKey('default-profit-field'),
                  controller: _percent,
                  enabled: loaded,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: l.defaultProfitPercent,
                    suffixText: '%',
                    errorText: _percent.text.isEmpty && !loaded
                        ? null
                        : profitErrorText(_parsed.error, l),
                  ),
                  onChanged: (v) =>
                      setState(() => _parsed = parseProfitPercent(v)),
                ),
                const SizedBox(height: Spacing.sm),
                PricingPreviewCard(profitBp: _parsed.bp),
                const SizedBox(height: Spacing.md),
                PrimaryButton(
                  icon: Icons.check_rounded,
                  label: l.save,
                  onPressed: canSave ? _save : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Settings → Language: English, Filipino, or whatever the phone uses.
class _LanguageTile extends ConsumerWidget {
  const _LanguageTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final current = ref.watch(localeProvider)?.languageCode;
    String name(String? code) => switch (code) {
      'en' => l.languageEnglish,
      'fil' => l.languageFilipino,
      _ => l.languageSystem,
    };
    return ListTile(
      leading: const Icon(Icons.translate_rounded),
      title: Text(l.language),
      subtitle: Text(name(current)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final picked = await showDialog<(String?,)>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: Text(l.language),
            children: [
              RadioGroup<String?>(
                groupValue: current,
                onChanged: (v) => Navigator.pop(ctx, (v,)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final code in const [null, 'en', 'fil'])
                      RadioListTile<String?>(
                        value: code,
                        title: Text(name(code)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
        if (picked != null) {
          await ref.read(localeProvider.notifier).set(picked.$1);
        }
      },
    );
  }
}

class _AppearanceTile extends ConsumerWidget {
  const _AppearanceTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final current = ref.watch(themeModeProvider);
    String name(ThemeMode mode) => switch (mode) {
      ThemeMode.light => l.themeLight,
      ThemeMode.dark => l.themeDark,
      ThemeMode.system => l.languageSystem,
    };
    return ListTile(
      leading: const Icon(Icons.contrast_rounded),
      title: Text(l.appearance),
      subtitle: Text(name(current)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final picked = await showDialog<ThemeMode>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: Text(l.appearance),
            children: [
              RadioGroup<ThemeMode>(
                groupValue: current,
                onChanged: (v) => Navigator.pop(ctx, v),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final mode in const [
                      ThemeMode.system,
                      ThemeMode.light,
                      ThemeMode.dark,
                    ])
                      RadioListTile<ThemeMode>(
                        value: mode,
                        title: Text(name(mode)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
        if (picked != null) {
          await ref.read(themeModeProvider.notifier).set(picked);
        }
      },
    );
  }
}
