import 'dart:io';

import 'package:path/path.dart' as p;

/// Simple size-based rotating log file for release support logs.
class RotatingLogFile {
  RotatingLogFile(
    this.directoryPath, {
    this.maxBytes = 512 * 1024,
    this.maxFiles = 3,
  });

  final String directoryPath;
  final int maxBytes;
  final int maxFiles;

  void write(String line) {
    try {
      final dir = Directory(directoryPath);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final current = File(p.join(directoryPath, 'tindify.log'));
      final bytes = '$line\n'.codeUnits.length;
      if (current.existsSync() && current.lengthSync() + bytes > maxBytes) {
        _rotate(current);
      }
      current.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
    } catch (_) {
      // Logging must never crash the app.
    }
  }

  void _rotate(File current) {
    final oldest = File(p.join(directoryPath, 'tindify.$maxFiles.log'));
    if (oldest.existsSync()) oldest.deleteSync();
    for (var i = maxFiles - 1; i >= 1; i--) {
      final from = File(p.join(directoryPath, 'tindify.$i.log'));
      final to = File(p.join(directoryPath, 'tindify.${i + 1}.log'));
      if (from.existsSync()) {
        if (to.existsSync()) to.deleteSync();
        from.renameSync(to.path);
      }
    }
    current.renameSync(p.join(directoryPath, 'tindify.1.log'));
  }
}
