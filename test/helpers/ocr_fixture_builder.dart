import 'dart:math' as math;

import 'package:tindify/features/receipt_scanning/domain/ocr_result.dart';

/// One piece of printed text: [text] starting at [x], [y] (top) and spanning
/// [width] pixels. Each whitespace-separated word becomes one OCR element.
class FixtureCell {
  const FixtureCell(this.text, this.x, this.y, this.width, {this.confidence});

  final String text;
  final double x;
  final double y;
  final double width;

  /// ML Kit confidence for the cell's line and elements; null = unreported.
  final double? confidence;
}

/// Builds synthetic [OcrResult]s that look like ML Kit output, including its
/// awkward habits: description and amount columns in separate blocks, lines
/// out of reading order, and skewed photos.
///
/// ```dart
/// final ocr = (OcrFixtureBuilder()
///       ..left('NESCAFE 3IN1 28G', y: 200)
///       ..right('300.00', y: 200))
///     .build(splitColumns: true, shuffleSeed: 7, skewDegrees: 3);
/// ```
class OcrFixtureBuilder {
  OcrFixtureBuilder({
    this.imageWidth = 1000,
    this.charWidth = 14,
    this.lineHeight = 28,
  });

  final int imageWidth;

  /// Width of one printed character (monospace thermal-printer style).
  final double charWidth;
  final double lineHeight;

  /// Default x positions for [left], quantity/unit and [right] columns.
  static const double leftX = 40;
  static const double quantityX = 560;
  static const double unitPriceRight = 790;
  static const double amountRight = 960;

  final List<FixtureCell> _cells = [];

  /// Adds a cell from a `(text, x, y, width)` tuple.
  void add(
    String text,
    double x,
    double y,
    double width, {
    double? confidence,
  }) => _cells.add(FixtureCell(text, x, y, width, confidence: confidence));

  /// Adds several `(text, x, y, width)` tuples.
  void addAll(Iterable<(String, double, double, double)> tuples) {
    for (final (text, x, y, width) in tuples) {
      add(text, x, y, width);
    }
  }

  /// Text starting at [x] (default: the left margin), width from its length.
  void left(
    String text, {
    required double y,
    double x = leftX,
    double? confidence,
  }) => add(text, x, y, _width(text), confidence: confidence);

  /// Text right-aligned at [right] (default: the amount column).
  void right(
    String text, {
    required double y,
    double right = amountRight,
    double? confidence,
  }) =>
      add(text, right - _width(text), y, _width(text), confidence: confidence);

  /// A typical item row: description at the left, optional quantity and unit
  /// price columns, and the line total right-aligned.
  void item(
    double y,
    String description, {
    String? quantity,
    String? unitPrice,
    String? total,
    double? confidence,
  }) {
    left(description, y: y, confidence: confidence);
    if (quantity != null) {
      left(quantity, y: y, x: quantityX, confidence: confidence);
    }
    if (unitPrice != null) {
      right(unitPrice, y: y, right: unitPriceRight, confidence: confidence);
    }
    if (total != null) right(total, y: y, confidence: confidence);
  }

  /// A label at the left and an amount right-aligned on the same row.
  void labelled(String label, String amount, {required double y}) {
    left(label, y: y);
    right(amount, y: y);
  }

  double _width(String text) => text.length * charWidth;

  /// Builds the OCR result.
  ///
  /// - [splitColumns]: cells starting left of [columnSplitX] go in one block
  ///   and the rest in another, like ML Kit's column-split output.
  /// - [shuffleSeed]: shuffles line order inside blocks and block order.
  /// - [skewDegrees]: rotates every point around the image origin and
  ///   reports the angle on lines and elements.
  OcrResult build({
    bool splitColumns = false,
    double columnSplitX = 500,
    int? shuffleSeed,
    double skewDegrees = 0,
  }) {
    final rotate = _rotation(skewDegrees);
    final angle = skewDegrees == 0 ? null : skewDegrees;
    final lines = [
      for (final cell in _cells) (cell: cell, line: _line(cell, rotate, angle)),
    ];

    List<List<OcrLine>> groups;
    if (splitColumns) {
      groups = [
        [
          for (final l in lines)
            if (l.cell.x < columnSplitX) l.line,
        ],
        [
          for (final l in lines)
            if (l.cell.x >= columnSplitX) l.line,
        ],
      ].where((g) => g.isNotEmpty).toList();
    } else {
      final byRow = <double, List<OcrLine>>{};
      for (final l in lines) {
        byRow.putIfAbsent(l.cell.y, () => []).add(l.line);
      }
      groups = byRow.values.toList();
    }

    if (shuffleSeed != null) {
      final random = math.Random(shuffleSeed);
      for (final group in groups) {
        group.shuffle(random);
      }
      groups.shuffle(random);
    }

    final maxY = _cells.isEmpty ? 0.0 : _cells.map((c) => c.y).reduce(math.max);
    return OcrResult(
      imageWidth: imageWidth,
      imageHeight: (maxY + lineHeight + 100).ceil(),
      blocks: [for (final group in groups) _block(group, angle)],
    );
  }

  OcrLine _line(FixtureCell cell, _Rotate rotate, double? angle) {
    final perChar = cell.text.isEmpty ? 0.0 : cell.width / cell.text.length;
    final elements = <OcrElement>[];
    for (final word in RegExp(r'\S+').allMatches(cell.text)) {
      final corners = _corners(
        cell.x + word.start * perChar,
        cell.y,
        cell.x + word.end * perChar,
        cell.y + lineHeight,
        rotate,
      );
      elements.add(
        OcrElement(
          text: word.group(0)!,
          boundingBox: _bounds(corners),
          cornerPoints: corners,
          angle: angle,
          confidence: cell.confidence,
        ),
      );
    }
    final corners = _corners(
      cell.x,
      cell.y,
      cell.x + cell.width,
      cell.y + lineHeight,
      rotate,
    );
    return OcrLine(
      text: cell.text,
      boundingBox: _bounds(corners),
      cornerPoints: corners,
      elements: elements,
      angle: angle,
      confidence: cell.confidence,
    );
  }

  static OcrBlock _block(List<OcrLine> lines, double? angle) {
    final points = [for (final line in lines) ...line.cornerPoints];
    final box = _bounds(points);
    return OcrBlock(
      text: lines.map((l) => l.text).join('\n'),
      boundingBox: box,
      cornerPoints: [
        OcrPoint(box.left, box.top),
        OcrPoint(box.right, box.top),
        OcrPoint(box.right, box.bottom),
        OcrPoint(box.left, box.bottom),
      ],
      lines: lines,
      angle: angle,
    );
  }

  static List<OcrPoint> _corners(
    double left,
    double top,
    double right,
    double bottom,
    _Rotate rotate,
  ) => [
    rotate(OcrPoint(left, top)),
    rotate(OcrPoint(right, top)),
    rotate(OcrPoint(right, bottom)),
    rotate(OcrPoint(left, bottom)),
  ];

  static OcrRect _bounds(List<OcrPoint> points) => OcrRect(
    left: points.map((p) => p.x).reduce(math.min),
    top: points.map((p) => p.y).reduce(math.min),
    right: points.map((p) => p.x).reduce(math.max),
    bottom: points.map((p) => p.y).reduce(math.max),
  );

  /// Clockwise rotation (image y axis points down) by [degrees].
  static _Rotate _rotation(double degrees) {
    final radians = degrees * math.pi / 180;
    final cos = math.cos(radians);
    final sin = math.sin(radians);
    return (p) => OcrPoint(p.x * cos - p.y * sin, p.x * sin + p.y * cos);
  }
}

typedef _Rotate = OcrPoint Function(OcrPoint);
