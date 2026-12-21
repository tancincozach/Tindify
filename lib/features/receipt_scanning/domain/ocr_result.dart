import 'dart:convert';

/// Plain Dart OCR result. No ML Kit, Flutter or plugin types leave
/// [ReceiptOcrService], so parsing and future fixtures stay portable.
class OcrPoint {
  const OcrPoint(this.x, this.y);
  final double x;
  final double y;

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  factory OcrPoint.fromJson(Map<String, dynamic> json) =>
      OcrPoint((json['x'] as num).toDouble(), (json['y'] as num).toDouble());
}

class OcrRect {
  const OcrRect({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;

  Map<String, dynamic> toJson() => {
    'left': left,
    'top': top,
    'right': right,
    'bottom': bottom,
  };

  factory OcrRect.fromJson(Map<String, dynamic> json) => OcrRect(
    left: (json['left'] as num).toDouble(),
    top: (json['top'] as num).toDouble(),
    right: (json['right'] as num).toDouble(),
    bottom: (json['bottom'] as num).toDouble(),
  );
}

class OcrElement {
  const OcrElement({
    required this.text,
    required this.boundingBox,
    required this.cornerPoints,
    this.angle,
    this.confidence,
  });
  final String text;
  final OcrRect boundingBox;
  final List<OcrPoint> cornerPoints;
  final double? angle;
  final double? confidence;

  Map<String, dynamic> toJson() => {
    'text': text,
    'bounding_box': boundingBox.toJson(),
    'corner_points': cornerPoints.map((p) => p.toJson()).toList(),
    'angle': angle,
    'confidence': confidence,
  };

  factory OcrElement.fromJson(Map<String, dynamic> json) => OcrElement(
    text: json['text'] as String? ?? '',
    boundingBox: OcrRect.fromJson(
      Map<String, dynamic>.from(json['bounding_box'] as Map),
    ),
    cornerPoints: (json['corner_points'] as List? ?? [])
        .map((p) => OcrPoint.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList(),
    angle: (json['angle'] as num?)?.toDouble(),
    confidence: (json['confidence'] as num?)?.toDouble(),
  );
}

class OcrLine {
  const OcrLine({
    required this.text,
    required this.boundingBox,
    required this.cornerPoints,
    required this.elements,
    this.angle,
    this.confidence,
  });
  final String text;
  final OcrRect boundingBox;
  final List<OcrPoint> cornerPoints;
  final List<OcrElement> elements;
  final double? angle;
  final double? confidence;

  Map<String, dynamic> toJson() => {
    'text': text,
    'bounding_box': boundingBox.toJson(),
    'corner_points': cornerPoints.map((p) => p.toJson()).toList(),
    'angle': angle,
    'confidence': confidence,
    'elements': elements.map((e) => e.toJson()).toList(),
  };

  factory OcrLine.fromJson(Map<String, dynamic> json) => OcrLine(
    text: json['text'] as String? ?? '',
    boundingBox: OcrRect.fromJson(
      Map<String, dynamic>.from(json['bounding_box'] as Map),
    ),
    cornerPoints: (json['corner_points'] as List? ?? [])
        .map((p) => OcrPoint.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList(),
    angle: (json['angle'] as num?)?.toDouble(),
    confidence: (json['confidence'] as num?)?.toDouble(),
    elements: (json['elements'] as List? ?? [])
        .map((e) => OcrElement.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}

class OcrBlock {
  const OcrBlock({
    required this.text,
    required this.boundingBox,
    required this.cornerPoints,
    required this.lines,
    this.angle,
    this.confidence,
  });
  final String text;
  final OcrRect boundingBox;
  final List<OcrPoint> cornerPoints;
  final List<OcrLine> lines;
  final double? angle;
  final double? confidence;

  Map<String, dynamic> toJson() => {
    'text': text,
    'bounding_box': boundingBox.toJson(),
    'corner_points': cornerPoints.map((p) => p.toJson()).toList(),
    'angle': angle,
    'confidence': confidence,
    'lines': lines.map((l) => l.toJson()).toList(),
  };

  factory OcrBlock.fromJson(Map<String, dynamic> json) => OcrBlock(
    text: json['text'] as String? ?? '',
    boundingBox: OcrRect.fromJson(
      Map<String, dynamic>.from(json['bounding_box'] as Map),
    ),
    cornerPoints: (json['corner_points'] as List? ?? [])
        .map((p) => OcrPoint.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList(),
    angle: (json['angle'] as num?)?.toDouble(),
    confidence: (json['confidence'] as num?)?.toDouble(),
    lines: (json['lines'] as List? ?? [])
        .map((l) => OcrLine.fromJson(Map<String, dynamic>.from(l as Map)))
        .toList(),
  );
}

class OcrResult {
  const OcrResult({
    required this.imageWidth,
    required this.imageHeight,
    required this.blocks,
  });

  final int imageWidth;
  final int imageHeight;
  final List<OcrBlock> blocks;

  Iterable<OcrLine> get lines => blocks.expand((b) => b.lines);
  Iterable<OcrElement> get elements => lines.expand((l) => l.elements);

  String get fullText => blocks
      .map((b) => b.lines.map((l) => l.text).join('\n'))
      .where((s) => s.trim().isNotEmpty)
      .join('\n');

  Map<String, dynamic> toJson() => {
    'image_width': imageWidth,
    'image_height': imageHeight,
    'blocks': blocks.map((b) => b.toJson()).toList(),
  };

  String toJsonString({bool pretty = false}) => pretty
      ? const JsonEncoder.withIndent('  ').convert(toJson())
      : jsonEncode(toJson());

  factory OcrResult.fromJson(Map<String, dynamic> json) => OcrResult(
    imageWidth: (json['image_width'] as num?)?.toInt() ?? 0,
    imageHeight: (json['image_height'] as num?)?.toInt() ?? 0,
    blocks: (json['blocks'] as List? ?? [])
        .map((b) => OcrBlock.fromJson(Map<String, dynamic>.from(b as Map)))
        .toList(),
  );

  factory OcrResult.fromJsonString(String source) =>
      OcrResult.fromJson(Map<String, dynamic>.from(jsonDecode(source) as Map));
}

/// Unreadability heuristic for Phase 2 processing state. Calibration against
/// real dumps happens once real receipt fixtures are collected.
abstract final class OcrQuality {
  static final _monetary = RegExp(
    r'(?:₱|\bPHP\b|\bPhp\b|\bP\b)\s*\d|\d[\d,]*\.\d{2}\b',
  );
  static final _word = RegExp(r'[A-Za-z0-9]');

  static bool isUnreadable(OcrResult result) {
    final text = result.fullText;
    final meaningfulChars = _word.allMatches(text).length;
    if (meaningfulChars < 6) return true;
    return !_monetary.hasMatch(text);
  }
}
