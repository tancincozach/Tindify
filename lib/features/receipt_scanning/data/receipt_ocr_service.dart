import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;

import '../domain/ocr_result.dart';

abstract interface class ReceiptOcrService {
  Future<OcrResult> recognize(String imagePath);
}

/// Real on-device OCR using the bundled ML Kit Latin text recognizer.
class MlKitReceiptOcrService implements ReceiptOcrService {
  const MlKitReceiptOcrService();

  @override
  Future<OcrResult> recognize(String imagePath) async {
    if (!File(imagePath).existsSync()) {
      throw StateError('Receipt image not found: $imagePath');
    }
    final dimensions = await compute(_readImageDimensions, imagePath);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final input = InputImage.fromFilePath(imagePath);
      final recognized = await recognizer.processImage(input);
      return OcrResult(
        imageWidth: dimensions[0],
        imageHeight: dimensions[1],
        blocks: [for (final block in recognized.blocks) _blockFromMlKit(block)],
      );
    } finally {
      await recognizer.close();
    }
  }
}

/// Reads the image size from its header only (no pixel decode), in a
/// background isolate. ML Kit reports boxes in the orientation-corrected
/// frame, so EXIF orientations 5-8 (quarter turns) swap width and height.
List<int> _readImageDimensions(String path) {
  final bytes = File(path).readAsBytesSync();
  final decoder = img.findDecoderForData(bytes);
  final info = decoder?.startDecode(bytes);
  if (info == null) {
    throw const FormatException('Could not read receipt image.');
  }
  final orientation = decoder is img.JpegDecoder
      ? img.decodeJpgExif(bytes)?.imageIfd.orientation
      : null;
  final quarterTurn = orientation != null && orientation >= 5;
  return quarterTurn ? [info.height, info.width] : [info.width, info.height];
}

/// Fallback when ML Kit reports no angle: the slope of the top edge, in
/// degrees (the same unit ML Kit uses for `TextLine.angle`).
double? _angleFromPoints(List<math.Point<int>> points) {
  if (points.length < 2) return null;
  final dx = points[1].x - points[0].x;
  final dy = points[1].y - points[0].y;
  if (dx == 0 && dy == 0) return null;
  return math.atan2(dy.toDouble(), dx.toDouble()) * 180 / math.pi;
}

OcrRect _rect(Rect rect) => OcrRect(
  left: rect.left.toDouble(),
  top: rect.top.toDouble(),
  right: rect.right.toDouble(),
  bottom: rect.bottom.toDouble(),
);

List<OcrPoint> _points(List<math.Point<int>> points) => [
  for (final p in points) OcrPoint(p.x.toDouble(), p.y.toDouble()),
];

OcrElement _elementFromMlKit(TextElement element) {
  return OcrElement(
    text: element.text,
    boundingBox: _rect(element.boundingBox),
    cornerPoints: _points(element.cornerPoints),
    angle: element.angle ?? _angleFromPoints(element.cornerPoints),
    confidence: element.confidence,
  );
}

OcrLine _lineFromMlKit(TextLine line) {
  return OcrLine(
    text: line.text,
    boundingBox: _rect(line.boundingBox),
    cornerPoints: _points(line.cornerPoints),
    angle: line.angle ?? _angleFromPoints(line.cornerPoints),
    confidence: line.confidence,
    elements: [for (final e in line.elements) _elementFromMlKit(e)],
  );
}

OcrBlock _blockFromMlKit(TextBlock block) {
  return OcrBlock(
    text: block.text,
    boundingBox: _rect(block.boundingBox),
    cornerPoints: _points(block.cornerPoints),
    angle: _angleFromPoints(block.cornerPoints),
    lines: [for (final l in block.lines) _lineFromMlKit(l)],
  );
}
