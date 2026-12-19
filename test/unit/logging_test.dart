import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/logging/rotating_log_file.dart';

void main() {
  test('RotatingLogFile rotates by size and keeps maxFiles', () async {
    final dir = await Directory.systemTemp.createTemp('tindify_log_');
    final log = RotatingLogFile(dir.path, maxBytes: 20, maxFiles: 2);
    for (var i = 0; i < 5; i++) {
      log.write('line-$i-1234567890');
    }
    expect(File('${dir.path}/tindify.log').existsSync(), isTrue);
    expect(File('${dir.path}/tindify.1.log').existsSync(), isTrue);
    expect(File('${dir.path}/tindify.2.log').existsSync(), isTrue);
    expect(File('${dir.path}/tindify.3.log').existsSync(), isFalse);
    final latest = File('${dir.path}/tindify.log').readAsStringSync();
    expect(latest, contains('line-4'));
    await dir.delete(recursive: true);
  });
}
