import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';

class BackupManifest {
  const BackupManifest({
    required this.format,
    required this.formatVersion,
    required this.schemaVersion,
    required this.appVersion,
    required this.createdAt,
    required this.storeName,
    required this.dbSha256,
  });
  final String format;
  final int formatVersion;
  final int schemaVersion;
  final String appVersion;
  final String createdAt;
  final String storeName;
  final String dbSha256;

  Map<String, dynamic> toJson() => {
    'format': format,
    'format_version': formatVersion,
    'schema_version': schemaVersion,
    'app_version': appVersion,
    'created_at': createdAt,
    'store_name': storeName,
    'db_sha256': dbSha256,
  };

  static BackupManifest fromJson(Map<String, dynamic> json) {
    return BackupManifest(
      format: json['format'] as String? ?? '',
      formatVersion: json['format_version'] as int? ?? 0,
      schemaVersion: json['schema_version'] as int? ?? 0,
      appVersion: json['app_version'] as String? ?? '',
      createdAt: json['created_at'] as String? ?? '',
      storeName: json['store_name'] as String? ?? '',
      dbSha256: json['db_sha256'] as String? ?? '',
    );
  }
}

class ValidatedBackup {
  const ValidatedBackup({required this.manifest, required this.dbBytes});
  final BackupManifest manifest;
  final Uint8List dbBytes;
}

/// Backup file format per ADR-0007 and INV-19.
class BackupService {
  BackupService(this.db, this.dbPath, {required this.appVersion});

  final AppDatabase db;
  final String dbPath;
  final String appVersion;

  Future<Uint8List> exportBackupBytes() async {
    final dir = await Directory.systemTemp.createTemp('tindify_backup_');
    final snapshotPath = p.join(dir.path, 'snapshot.sqlite');
    try {
      final escaped = snapshotPath.replaceAll("'", "''");
      await db.customStatement("VACUUM INTO '$escaped'");
      final dbBytes = await File(snapshotPath).readAsBytes();
      final store = await db.currentStore();
      final manifest = BackupManifest(
        format: 'tindify-backup',
        formatVersion: 1,
        schemaVersion: db.schemaVersion,
        appVersion: appVersion,
        createdAt: DateTime.now().toUtc().toIso8601String(),
        storeName: store?.name ?? '',
        dbSha256: sha256.convert(dbBytes).toString(),
      );
      final archive = Archive()
        ..addFile(
          ArchiveFile.string(
            'manifest.json',
            const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
          ),
        )
        ..addFile(ArchiveFile.bytes('tindify.sqlite', dbBytes));
      final encoded = ZipEncoder().encode(archive);
      return Uint8List.fromList(encoded);
    } finally {
      await dir.delete(recursive: true);
    }
  }

  /// Validates format, checksum, schema compatibility, integrity and FKs.
  Future<ValidatedBackup> validateBackupBytes(Uint8List bytes) async {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const ValidationException('This is not a valid backup file.');
    }
    final manifestFile = archive.files
        .where((f) => f.isFile && f.name == 'manifest.json')
        .firstOrNull;
    final dbFile = archive.files
        .where((f) => f.isFile && f.name == 'tindify.sqlite')
        .firstOrNull;
    if (manifestFile == null || dbFile == null) {
      throw const ValidationException('Backup is missing required files.');
    }
    final Map<String, dynamic> json;
    try {
      json = jsonDecode(
        utf8.decode(manifestFile.content as List<int>),
      ) as Map<String, dynamic>;
    } catch (_) {
      throw const ValidationException('Backup manifest is invalid.');
    }
    final manifest = BackupManifest.fromJson(json);
    if (manifest.format != 'tindify-backup') {
      throw const ValidationException('Not a Tindify backup.');
    }
    if (manifest.formatVersion != 1) {
      throw const ValidationException('Unsupported backup format version.');
    }
    if (manifest.schemaVersion > db.schemaVersion) {
      throw const ValidationException(
        'This backup was created by a newer app version.',
      );
    }
    final dbBytes = Uint8List.fromList(dbFile.content as List<int>);
    if (sha256.convert(dbBytes).toString() != manifest.dbSha256) {
      throw const ValidationException('Backup checksum mismatch.');
    }

    final dir = await Directory.systemTemp.createTemp('tindify_verify_');
    final tempFile = File(p.join(dir.path, 'verify.sqlite'));
    try {
      await tempFile.writeAsBytes(dbBytes, flush: true);
      final handle = sqlite.sqlite3.open(
        tempFile.path,
        mode: sqlite.OpenMode.readOnly,
      );
      try {
        final integrity = handle.select('PRAGMA integrity_check');
        final ok =
            integrity.length == 1 && integrity.first.values.first == 'ok';
        if (!ok) {
          throw const ValidationException('Backup database is corrupted.');
        }
        final fk = handle.select('PRAGMA foreign_key_check');
        if (fk.isNotEmpty) {
          throw const ValidationException(
            'Backup database failed foreign key checks.',
          );
        }
      } finally {
        handle.close();
      }
    } finally {
      await dir.delete(recursive: true);
    }
    return ValidatedBackup(manifest: manifest, dbBytes: dbBytes);
  }

  /// Backs up the current database, then stages the validated incoming
  /// database for swap on next app start.
  Future<String> stageRestore(
    ValidatedBackup backup, {
    required String appBackupDir,
    int keepPreRestoreBackups = 5,
  }) async {
    final dir = Directory(appBackupDir);
    await dir.create(recursive: true);
    final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    final currentBackup = await exportBackupBytes();
    final backupPath = p.join(
      appBackupDir,
      'pre-restore-$stamp.tindify-backup',
    );
    await File(backupPath).writeAsBytes(currentBackup, flush: true);
    final pending = File('$dbPath.pending-restore');
    await pending.writeAsBytes(backup.dbBytes, flush: true);
    // ADR-0007: keep only the most recent automatic pre-restore backups.
    final existing =
        dir
            .listSync()
            .whereType<File>()
            .where((f) => p.basename(f.path).startsWith('pre-restore-'))
            .toList()
          ..sort((a, b) => b.path.compareTo(a.path));
    for (final old in existing.skip(keepPreRestoreBackups)) {
      await old.delete();
    }
    return backupPath;
  }

  /// Applies a staged restore while no database connection is open.
  static bool applyPendingRestore(String dbPath) {
    final pending = File('$dbPath.pending-restore');
    if (!pending.existsSync()) return false;
    final current = File(dbPath);
    if (current.existsSync()) {
      final safety = File('$dbPath.pre-restore');
      current.copySync(safety.path);
      current.deleteSync();
    }
    for (final suffix in ['-wal', '-shm']) {
      final side = File('$dbPath$suffix');
      if (side.existsSync()) side.deleteSync();
    }
    pending.renameSync(dbPath);
    return true;
  }
}
