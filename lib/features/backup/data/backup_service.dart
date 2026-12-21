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
    this.images = const [],
  });
  final String format;
  final int formatVersion;
  final int schemaVersion;
  final String appVersion;
  final String createdAt;
  final String storeName;
  final String dbSha256;

  /// Receipt images (format v2): paths relative to the receipt image root.
  final List<BackupImageEntry> images;

  Map<String, dynamic> toJson() => {
    'format': format,
    'format_version': formatVersion,
    'schema_version': schemaVersion,
    'app_version': appVersion,
    'created_at': createdAt,
    'store_name': storeName,
    'db_sha256': dbSha256,
    if (formatVersion >= 2) 'images': [for (final i in images) i.toJson()],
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
      images: [
        for (final entry in (json['images'] as List<dynamic>? ?? const []))
          if (entry is Map<String, dynamic>) BackupImageEntry.fromJson(entry),
      ],
    );
  }
}

/// One receipt image in a backup: its path under the receipt image root and
/// the SHA-256 of its bytes.
class BackupImageEntry {
  const BackupImageEntry({required this.path, required this.sha256});
  final String path;
  final String sha256;

  Map<String, dynamic> toJson() => {'path': path, 'sha256': sha256};

  static BackupImageEntry fromJson(Map<String, dynamic> json) =>
      BackupImageEntry(
        path: json['path'] as String? ?? '',
        sha256: json['sha256'] as String? ?? '',
      );
}

class ValidatedBackup {
  const ValidatedBackup({
    required this.manifest,
    required this.dbBytes,
    this.images = const {},
  });
  final BackupManifest manifest;
  final Uint8List dbBytes;

  /// Verified receipt image bytes by relative path (empty for format v1).
  final Map<String, Uint8List> images;
}

/// Backup file format per ADR-0007 and INV-19.
///
/// Format v2 also carries the kept receipt image of each purchase under
/// `receipt_images/`, listed with checksums in the manifest. v1 backups
/// (database only) are still accepted.
class BackupService {
  BackupService(
    this.db,
    this.dbPath, {
    required this.appVersion,
    this.receiptImageRoot,
  });

  final AppDatabase db;
  final String dbPath;
  final String appVersion;

  /// Root of the app-private receipt images; null when images are not
  /// managed (they are then neither backed up nor restored).
  final Directory? receiptImageRoot;

  static const currentFormatVersion = 2;
  static const imagesFolder = 'receipt_images';

  /// Only kept purchase images are backed up; the path pattern also keeps a
  /// crafted backup from writing outside the image folder.
  static final _imagePath = RegExp(r'^purchases/[A-Za-z0-9_-]+\.jpg$');

  /// Suffix of the staged image folder, next to [receiptImageRoot].
  static const pendingImagesSuffix = '.pending-restore';

  Future<Uint8List> exportBackupBytes() async {
    final dir = await Directory.systemTemp.createTemp('tindify_backup_');
    final snapshotPath = p.join(dir.path, 'snapshot.sqlite');
    try {
      final escaped = snapshotPath.replaceAll("'", "''");
      await db.customStatement("VACUUM INTO '$escaped'");
      final dbBytes = await File(snapshotPath).readAsBytes();
      final store = await db.currentStore();
      final images = await _readPurchaseImages(snapshotPath);
      final manifest = BackupManifest(
        format: 'tindify-backup',
        formatVersion: currentFormatVersion,
        schemaVersion: db.schemaVersion,
        appVersion: appVersion,
        createdAt: DateTime.now().toUtc().toIso8601String(),
        storeName: store?.name ?? '',
        dbSha256: sha256.convert(dbBytes).toString(),
        images: [
          for (final entry in images.entries)
            BackupImageEntry(
              path: entry.key,
              sha256: sha256.convert(entry.value).toString(),
            ),
        ],
      );
      final archive = Archive()
        ..addFile(
          ArchiveFile.string(
            'manifest.json',
            const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
          ),
        )
        ..addFile(ArchiveFile.bytes('tindify.sqlite', dbBytes));
      for (final entry in images.entries) {
        archive.addFile(
          ArchiveFile.bytes('$imagesFolder/${entry.key}', entry.value),
        );
      }
      final encoded = ZipEncoder().encode(archive);
      return Uint8List.fromList(encoded);
    } finally {
      await dir.delete(recursive: true);
    }
  }

  /// Bytes of every kept purchase image referenced by the snapshot. Paths
  /// come from the snapshot so images and rows always match; files that are
  /// missing on disk are skipped (the purchase simply has no photo).
  Future<Map<String, Uint8List>> _readPurchaseImages(String snapshot) async {
    final root = receiptImageRoot;
    if (root == null) return const {};
    final handle = sqlite.sqlite3.open(
      snapshot,
      mode: sqlite.OpenMode.readOnly,
    );
    final List<String> paths;
    try {
      paths = [
        for (final row in handle.select(
          'SELECT image_path FROM stock_purchases '
          'WHERE image_path IS NOT NULL ORDER BY image_path',
        ))
          row.values.first as String,
      ];
    } finally {
      handle.close();
    }
    final images = <String, Uint8List>{};
    for (final path in paths) {
      if (!_imagePath.hasMatch(path)) continue;
      final file = File(p.join(root.path, path));
      if (await file.exists()) images[path] = await file.readAsBytes();
    }
    return images;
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
    if (manifest.formatVersion < 1 ||
        manifest.formatVersion > currentFormatVersion) {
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
    final images = <String, Uint8List>{};
    for (final entry in manifest.images) {
      if (!_imagePath.hasMatch(entry.path)) {
        throw const ValidationException('Backup contains an invalid file.');
      }
      final file = archive.files
          .where((f) => f.isFile && f.name == '$imagesFolder/${entry.path}')
          .firstOrNull;
      if (file == null) {
        throw const ValidationException('Backup is missing required files.');
      }
      final bytes = Uint8List.fromList(file.content as List<int>);
      if (sha256.convert(bytes).toString() != entry.sha256) {
        throw const ValidationException('Backup checksum mismatch.');
      }
      images[entry.path] = bytes;
    }
    return ValidatedBackup(
      manifest: manifest,
      dbBytes: dbBytes,
      images: images,
    );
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
    // Images are staged before the database: the database file is what
    // marks a restore as pending, so a crash in between stages nothing.
    final root = receiptImageRoot;
    if (root != null) {
      final staged = Directory('${root.path}$pendingImagesSuffix');
      // Never apply images staged by an earlier, abandoned restore.
      if (await staged.exists()) await staged.delete(recursive: true);
      // A v1 backup has no images: current images are left as they are.
      if (backup.manifest.formatVersion >= 2) {
        for (final entry in backup.images.entries) {
          final file = File(p.join(staged.path, entry.key));
          await file.parent.create(recursive: true);
          await file.writeAsBytes(entry.value, flush: true);
        }
        await staged.create(recursive: true);
      }
    }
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
  ///
  /// With [receiptImageRootPath], the staged receipt images replace the
  /// current ones (kept once as `<root>.pre-restore`). Images are swapped
  /// before the database, so a crash in between is finished on next start.
  static bool applyPendingRestore(
    String dbPath, {
    String? receiptImageRootPath,
  }) {
    final pending = File('$dbPath.pending-restore');
    if (!pending.existsSync()) return false;
    if (receiptImageRootPath != null) {
      final staged = Directory('$receiptImageRootPath$pendingImagesSuffix');
      if (staged.existsSync()) {
        final current = Directory(receiptImageRootPath);
        final safety = Directory('$receiptImageRootPath.pre-restore');
        if (safety.existsSync()) safety.deleteSync(recursive: true);
        if (current.existsSync()) current.renameSync(safety.path);
        staged.renameSync(receiptImageRootPath);
      }
    }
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
