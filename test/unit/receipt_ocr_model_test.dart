import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_ocr_dump_service.dart';
import 'package:tindify/features/receipt_scanning/domain/ocr_result.dart';

OcrResult _sample({required String text}) => OcrResult(
  imageWidth: 1000,
  imageHeight: 800,
  blocks: [
    OcrBlock(
      text: text,
      boundingBox: const OcrRect(left: 10, top: 20, right: 300, bottom: 60),
      cornerPoints: const [
        OcrPoint(10, 20),
        OcrPoint(300, 20),
        OcrPoint(300, 60),
        OcrPoint(10, 60),
      ],
      angle: 0.01,
      lines: [
        OcrLine(
          text: text,
          boundingBox: const OcrRect(left: 10, top: 20, right: 300, bottom: 60),
          cornerPoints: const [OcrPoint(10, 20), OcrPoint(300, 20)],
          angle: 0.01,
          confidence: 0.9,
          elements: [
            OcrElement(
              text: text,
              boundingBox: const OcrRect(
                left: 10,
                top: 20,
                right: 300,
                bottom: 60,
              ),
              cornerPoints: const [OcrPoint(10, 20), OcrPoint(300, 20)],
              angle: 0.01,
              confidence: 0.9,
            ),
          ],
        ),
      ],
    ),
  ],
);

void main() {
  test('OcrResult JSON round-trips blocks, lines, elements and geometry', () {
    final original = _sample(text: 'TOTAL 123.45');
    final restored = OcrResult.fromJsonString(original.toJsonString());
    expect(restored.imageWidth, 1000);
    expect(restored.imageHeight, 800);
    expect(restored.fullText, 'TOTAL 123.45');
    expect(restored.blocks.single.angle, 0.01);
    expect(restored.lines.single.confidence, 0.9);
    expect(restored.lines.single.elements.single.text, 'TOTAL 123.45');
    expect(restored.blocks.single.boundingBox.width, 290);
  });

  test('unreadable heuristic flags empty, short and amountless results', () {
    expect(OcrQuality.isUnreadable(_sample(text: 'abc')), isTrue);
    expect(
      OcrQuality.isUnreadable(_sample(text: 'SARI SARI STORE RECEIPT')),
      isTrue,
    );
    expect(OcrQuality.isUnreadable(_sample(text: 'TOTAL 123.45')), isFalse);
    expect(OcrQuality.isUnreadable(_sample(text: 'TOTAL ₱50')), isFalse);
  });

  test(
    'debug OCR dump writes pretty JSON to the external dump folder',
    () async {
      final dir = await Directory.systemTemp.createTemp('tindify_dump_');
      final service = ReceiptOcrDumpService(() async => dir);
      final path = await service.saveDump(
        _sample(text: 'TOTAL 123.45'),
        draftId: 'draft-1',
      );
      final file = File(path);
      expect(file.existsSync(), isTrue);
      expect(file.path, contains('ocr_dumps'));
      expect(file.readAsStringSync(), contains('"image_width": 1000'));
      expect(file.readAsStringSync(), contains('"text": "TOTAL 123.45"'));
      await dir.delete(recursive: true);
    },
  );
}
