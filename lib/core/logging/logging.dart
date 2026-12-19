import 'package:logging/logging.dart';
import 'package:flutter/foundation.dart';

/// Single root logger setup. Never log PINs or customer contact details.
void setupLogging() {
  Logger.root.level = kDebugMode ? Level.ALL : Level.INFO;
  Logger.root.onRecord.listen((record) {
    if (kDebugMode) {
      debugPrint(
        '${record.level.name}: ${record.loggerName}: ${record.message}',
      );
    }
  });
}
