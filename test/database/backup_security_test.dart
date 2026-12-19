import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/core/errors/app_exception.dart';
import 'package:tindify/features/backup/data/backup_service.dart';
import 'package:tindify/features/backup/data/csv_export_service.dart';
import 'package:csv/csv.dart';
import 'package:tindify/features/settings/data/security_service.dart';
import 'package:tindify/features/pos/data/sales_service.dart';

import '../helpers/test_helpers.dart';

class MemorySecretStore implements SecretStore {
  final values = <String, String>{};

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

void main() {
  group('SecurityService (PIN)', () {
    late TestHarness h;
    late MemorySecretStore store;
    late SecurityService security;

    setUp(() async {
      h = await TestHarness.create();
      await h.onboarded();
      store = MemorySecretStore();
      security = SecurityService(h.db, h.ids, h.clock, store, iterations: 1000);
    });

    tearDown(() async {
      await h.db.close();
    });

    test(
      'INV-20: PIN stored only as salted PBKDF2 hash, never plaintext',
      () async {
        expect(await security.isPinEnabled(), isFalse);
        await security.setPin('1234');
        expect(await security.isPinEnabled(), isTrue);
        expect(await h.db.boolSetting('security.pin_enabled'), isTrue);
        expect(await security.verifyPin('1234'), isTrue);
        expect(await security.verifyPin('9999'), isFalse);
        expect(await security.verifyPin('12'), isFalse);
        for (final value in store.values.values) {
          expect(value.contains('1234'), isFalse);
        }
        final audit = await h.db.select(h.db.auditEvents).get();
        expect(audit.any((a) => a.action == 'pin.changed'), isTrue);
        expect(audit.every((a) => !(a.details ?? '').contains('1234')), isTrue);
      },
    );

    test('PIN must be 4-6 digits; disable requires correct PIN', () async {
      await expectLater(
        security.setPin('12'),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        security.setPin('1234567'),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        security.setPin('12ab'),
        throwsA(isA<ValidationException>()),
      );
      await security.setPin('123456');
      await expectLater(
        security.disablePin('000000'),
        throwsA(isA<ValidationException>()),
      );
      expect(await security.isPinEnabled(), isTrue);
      await security.disablePin('123456');
      expect(await security.isPinEnabled(), isFalse);
      expect(await h.db.boolSetting('security.pin_enabled'), isFalse);
      expect(store.values, isEmpty);
    });
  });

  group('BackupService (ADR-0007, INV-19)', () {
    late Directory dir;
    late File file;
    late TestHarness h;
    late BackupService backup;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('tindify_backup_test_');
      file = File('${dir.path}/store.sqlite');
      final db = AppDatabase(NativeDatabase(file), debugChecks: true);
      h = await TestHarness.create(db: db);
      await h.onboarded();
      await h.createSimpleProduct();
      backup = BackupService(db, file.path, appVersion: '1.0.0');
    });

    tearDown(() async {
      await h.db.close();
      if (dir.existsSync()) await dir.delete(recursive: true);
    });

    test(
      'export produces valid zip with manifest, checksum and integrity',
      () async {
        final bytes = await backup.exportBackupBytes();
        final validated = await backup.validateBackupBytes(bytes);
        expect(validated.manifest.format, 'tindify-backup');
        expect(validated.manifest.formatVersion, 1);
        expect(validated.manifest.schemaVersion, h.db.schemaVersion);
        expect(validated.manifest.storeName, 'Sample Store');
        expect(validated.manifest.dbSha256.length, 64);
        expect(validated.dbBytes, isNotEmpty);
      },
    );

    test('rejects non-zip, checksum mismatch and newer schema', () async {
      await expectLater(
        backup.validateBackupBytes(Uint8List.fromList([1, 2, 3])),
        throwsA(isA<ValidationException>()),
      );
      final bytes = await backup.exportBackupBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      final manifestFile = archive.files.firstWhere(
        (f) => f.name == 'manifest.json',
      );
      final manifestJson = jsonDecode(
        utf8.decode(manifestFile.content as List<int>),
      ) as Map<String, dynamic>;

      // Checksum mismatch: alter sqlite bytes while keeping manifest.
      final badDb = Uint8List.fromList(
        (archive.files.firstWhere((f) => f.name == 'tindify.sqlite')).content
            as List<int>,
      );
      badDb[badDb.length ~/ 2] ^= 0xFF;
      final badChecksum = Archive()
        ..addFile(ArchiveFile.string('manifest.json', jsonEncode(manifestJson)))
        ..addFile(ArchiveFile.bytes('tindify.sqlite', badDb));
      await expectLater(
        backup.validateBackupBytes(
          Uint8List.fromList(ZipEncoder().encode(badChecksum)),
        ),
        throwsA(isA<ValidationException>()),
      );

      // Newer schema version.
      final newer = Map<String, dynamic>.from(manifestJson)
        ..['schema_version'] = 99;
      final newerArchive = Archive()
        ..addFile(ArchiveFile.string('manifest.json', jsonEncode(newer)))
        ..addFile(
          ArchiveFile.bytes(
            'tindify.sqlite',
            archive.files.firstWhere((f) => f.name == 'tindify.sqlite').content
                as List<int>,
          ),
        );
      await expectLater(
        backup.validateBackupBytes(
          Uint8List.fromList(ZipEncoder().encode(newerArchive)),
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test(
      'restore backs up current data, stages file and applies on restart',
      () async {
        final original = await backup.exportBackupBytes();
        // Change the live database after the backup was taken.
        await (h.db.update(h.db.stores))
            .write(const StoresCompanion(name: Value('Changed Store')));

        final validated = await backup.validateBackupBytes(original);
        final backupDir = '${dir.path}/backups';
        final preRestorePath = await backup.stageRestore(
          validated,
          appBackupDir: backupDir,
        );
        expect(File(preRestorePath).existsSync(), isTrue);
        expect(File('${file.path}.pending-restore').existsSync(), isTrue);

        await h.db.close();
        expect(BackupService.applyPendingRestore(file.path), isTrue);
        expect(File('${file.path}.pending-restore').existsSync(), isFalse);

        final reopened = AppDatabase(NativeDatabase(file), debugChecks: true);
        final store = await reopened.currentStore();
        expect(store!.name, 'Sample Store');
        expect((await reopened.select(reopened.products).get()).length, 1);
        await reopened.close();
      },
    );
    test(
      'keeps only the five most recent automatic pre-restore backups',
      () async {
        final backupDir = Directory('${dir.path}/backups');
        await backupDir.create(recursive: true);
        for (var i = 0; i < 7; i++) {
          await File('${backupDir.path}/pre-restore-${1000 + i}.tindify-backup')
              .writeAsString('old');
        }
        final original = await backup.exportBackupBytes();
        final validated = await backup.validateBackupBytes(original);
        await backup.stageRestore(validated, appBackupDir: backupDir.path);
        final remaining = backupDir
            .listSync()
            .whereType<File>()
            .where(
              (f) =>
                  f.path.contains('pre-restore-') &&
                  f.path.endsWith('.tindify-backup'),
            )
            .toList();
        expect(remaining.length, 5);
        final names = remaining.map((f) => f.uri.pathSegments.last).toSet();
        expect(names.contains('pre-restore-1000.tindify-backup'), isFalse);
        expect(names.contains('pre-restore-1001.tindify-backup'), isFalse);
        expect(names.contains('pre-restore-1002.tindify-backup'), isFalse);
        expect(names.contains('pre-restore-1006.tindify-backup'), isTrue);
      },
    );
  });

  group('CsvExportService', () {
    test(
      'exports readable CSV files with headers, rows and proper escaping',
      () async {
        final h = await TestHarness.create();
        await h.onboarded();
        final productId = await h.createSimpleProduct(name: 'Candy, "sweet"');
        final m = await h.methods();
        final pu = await h.onlyUnitId(productId);
        await h.customers.createCustomer(
          name: 'Mang Jose',
          openingBalanceCentavos: 500,
        );
        await h.sales.checkout(
          CheckoutRequest(
            saleId: h.ids.next(),
            lines: [CheckoutLineRequest(productUnitId: pu, baseQty: 1)],
            confirmedTotalCentavos: 500,
            payments: [
              PaymentAllocationRequest(
                paymentMethodId: m.cashId,
                amountCentavos: 500,
              ),
            ],
          ),
        );
        final categories = await h.db.select(h.db.expenseCategories).get();
        await h.expenses.recordExpense(
          expenseCategoryId: categories.first.id,
          description: 'Electric bill',
          amountCentavos: 300,
          paymentMethodId: m.cashId,
        );
        final service = CsvExportService(h.db);
        final files = await service.exportFiles();
        expect(files.keys.toSet(), {
          'sales.csv',
          'sale_items.csv',
          'products.csv',
          'customers.csv',
          'expenses.csv',
        });
        final salesRows = Csv().decode(files['sales.csv']!);
        expect(salesRows.first, contains('receipt_no'));
        expect(salesRows.length, 2);
        expect(salesRows[1][0], 'S-000001');
        expect(salesRows[1][6], '500');
        final productRows = Csv().decode(files['products.csv']!);
        expect(productRows[1][0], 'Candy, "sweet"');
        final customerRows = Csv().decode(files['customers.csv']!);
        expect(customerRows[1][2], '500');
        final expenseRows = Csv().decode(files['expenses.csv']!);
        expect(expenseRows[1][2], 'Electric bill');
        final zip = await service.exportZipBytes();
        expect(zip, isNotEmpty);
        final archive = ZipDecoder().decodeBytes(zip);
        expect(archive.files.map((f) => f.name).toSet(), files.keys.toSet());
        await h.db.close();
      },
    );
  });
}
