import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:tindify/features/receipt_scanning/data/receipt_ocr_service.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_parser_service.dart';

/// Runs the real bundled ML Kit recognizer over every image in
/// integration_test/fixtures. Skips when the folder is missing or empty.
///
/// When `<image name>.expected.json` sits next to an image, the OCR result
/// is also parsed and the receipt number, date, total and every line's
/// quantity, unit price and line total are checked.
///
/// On a device, push fixtures and point the test at them, e.g.:
///   adb push integration_test/fixtures /sdcard/Android/data/com.tindify.tindify/files/fixtures
///   flutter test integration_test/receipt_ocr_test.dart -d device-id \
///     --dart-define=RECEIPT_FIXTURES_DIR=/storage/emulated/0/Android/data/com.tindify.tindify/files/fixtures
///
/// Or serve them from the host, which needs no device storage access:
///   adb reverse tcp:8765 tcp:8765
///   (cd integration_test/fixtures && python3 -m http.server 8765)
///   flutter test integration_test/receipt_ocr_test.dart -d device-id \
///     --dart-define=RECEIPT_FIXTURES_URL=http://127.0.0.1:8765 \
///     --dart-define=RECEIPT_FIXTURE_FILES=receipt1.jpg,receipt2.jpg
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('real ML Kit OCR returns non-empty text for receipt fixtures', (
    tester,
  ) async {
    var root = const String.fromEnvironment(
      'RECEIPT_FIXTURES_DIR',
      defaultValue: 'integration_test/fixtures',
    );
    const url = String.fromEnvironment('RECEIPT_FIXTURES_URL');
    const names = String.fromEnvironment('RECEIPT_FIXTURE_FILES');
    if (url.isNotEmpty && names.isNotEmpty) {
      root = await _downloadFixtures(url, names.split(','));
    }
    final dir = Directory(root);
    if (!dir.existsSync()) {
      markTestSkipped(
        'No receipt fixture images found: "$root" does not exist.',
      );
      return;
    }
    final files = dir.listSync().whereType<File>().where((file) {
      final ext = p.extension(file.path).toLowerCase();
      return ext == '.jpg' || ext == '.jpeg' || ext == '.png';
    }).toList()..sort((a, b) => a.path.compareTo(b.path));
    if (files.isEmpty) {
      markTestSkipped(
        'No receipt fixture images found in "$root" (.jpg/.jpeg/.png).',
      );
      return;
    }
    const ocr = MlKitReceiptOcrService();
    for (final file in files) {
      final result = await ocr.recognize(file.path);
      final hasText = result.lines.any((line) => line.text.trim().isNotEmpty);
      expect(hasText, isTrue, reason: 'No OCR text for ${file.path}');

      final expectedFile = File(
        '${p.withoutExtension(file.path)}.expected.json',
      );
      if (!expectedFile.existsSync()) continue;
      final expected =
          jsonDecode(await expectedFile.readAsString()) as Map<String, dynamic>;
      final parsed = const ReceiptParserService().parse(
        result,
        today: DateTime(2026, 12, 21),
      );
      final name = p.basename(file.path);
      // ignore: avoid_print
      print(
        '$name: no=${parsed.receiptNumber.value} '
        'date=${parsed.receiptDate.value} total=${parsed.totalCentavos.value} '
        'lines=${[for (final l in parsed.lines) '${l.description}|${l.quantity.value}|${l.unitPriceCentavos.value}|${l.lineTotalCentavos.value}']}',
      );
      expect(
        parsed.receiptNumber.value,
        expected['receipt_number'],
        reason: name,
      );
      expect(parsed.receiptDate.value, expected['receipt_date'], reason: name);
      expect(
        parsed.totalCentavos.value,
        expected['total_centavos'],
        reason: name,
      );
      final lines = (expected['lines'] as List).cast<Map<String, dynamic>>();
      expect(parsed.lines.length, lines.length, reason: '$name line count');
      for (var i = 0; i < lines.length; i++) {
        final got = parsed.lines[i];
        expect(
          [
            got.quantity.value,
            got.unitPriceCentavos.value,
            got.lineTotalCentavos.value,
          ],
          [
            lines[i]['quantity'],
            lines[i]['unit_price_centavos'],
            lines[i]['line_total_centavos'],
          ],
          reason: '$name line ${i + 1}',
        );
      }
    }
  });
}

/// Downloads [names] (and any `<name>.expected.json`) from [baseUrl] into a
/// temporary folder and returns its path.
Future<String> _downloadFixtures(String baseUrl, List<String> names) async {
  final dir = await Directory.systemTemp.createTemp('receipt_fixtures_');
  final client = HttpClient();
  try {
    Future<void> fetch(String name, {required bool required}) async {
      final request = await client.getUrl(Uri.parse('$baseUrl/$name'));
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        if (required) throw StateError('Could not download $name');
        return;
      }
      final sink = File(p.join(dir.path, name)).openWrite();
      await response.pipe(sink);
    }

    for (final name in names.map((n) => n.trim()).where((n) => n.isNotEmpty)) {
      await fetch(name, required: true);
      await fetch('${p.withoutExtension(name)}.expected.json', required: false);
    }
  } finally {
    client.close();
  }
  return dir.path;
}
