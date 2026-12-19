import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import 'rotating_log_file.dart';

/// Single root logger setup. Never log PINs or customer contact details.
void setupLogging({String? logDirectory}) {
  Logger.root.level = kDebugMode ? Level.ALL : Level.INFO;
  final logFile = (!kDebugMode && logDirectory != null)
      ? RotatingLogFile(logDirectory)
      : null;
  Logger.root.onRecord.listen((record) {
    final line =
        '${record.time.toUtc().toIso8601String()} ${record.level.name} '
        '${record.loggerName}: ${record.message}';
    if (kDebugMode) debugPrint(line);
    logFile?.write(line);
  });
}
