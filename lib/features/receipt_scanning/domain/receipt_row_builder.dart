/// Rebuilds printed receipt rows from OCR elements.
///
/// ML Kit often returns the description column and the amount column as
/// separate blocks, and its lines are not guaranteed to be in reading order.
/// This stage ignores blocks and lines and works on elements only: it undoes
/// page skew, groups elements whose boxes overlap vertically, and sorts each
/// row left to right.
library;

import 'dart:math' as math;

import 'ocr_result.dart';

/// Minimum vertical overlap, as a fraction of the smaller box height, for an
/// element to join a row. Uncalibrated starting value: tune against real
/// receipt dumps in `test/fixtures/receipts/`.
const double kRowOverlapRatio = 0.5;

/// One OCR element placed in de-skewed page coordinates.
class ReceiptToken {
  const ReceiptToken({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.imageWidth,
    this.confidence,
  });

  final String text;

  /// De-skewed box in image pixels.
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// Width of the source image; 0 when the OCR result did not report one.
  final int imageWidth;

  /// ML Kit recognition confidence (0..1), when reported.
  final double? confidence;

  double get height => bottom - top;
  double get centerY => (top + bottom) / 2;

  /// Left edge as a fraction of the image width (0 when width is unknown).
  double get relLeft => imageWidth > 0 ? left / imageWidth : 0;

  /// Right edge as a fraction of the image width (0 when width is unknown).
  double get relRight => imageWidth > 0 ? right / imageWidth : 0;

  @override
  String toString() =>
      'ReceiptToken($text, ${left.toStringAsFixed(0)}..'
      '${right.toStringAsFixed(0)})';
}

/// One reconstructed printed row, tokens sorted left to right.
class ReceiptRow {
  const ReceiptRow(this.tokens);

  final List<ReceiptToken> tokens;

  String get text => tokens.map((t) => t.text).join(' ');
  double get top => tokens.map((t) => t.top).reduce(math.min);
  double get bottom => tokens.map((t) => t.bottom).reduce(math.max);

  /// Lowest reported confidence among the tokens, or null when none was
  /// reported.
  double? get minConfidence {
    double? lowest;
    for (final token in tokens) {
      final c = token.confidence;
      if (c != null && (lowest == null || c < lowest)) lowest = c;
    }
    return lowest;
  }

  @override
  String toString() => 'ReceiptRow($text)';
}

/// The rows of one receipt plus the horizontal extent of its content.
class ReceiptLayout {
  const ReceiptLayout({
    required this.rows,
    required this.contentLeft,
    required this.contentRight,
    required this.skewDegrees,
  });

  static const empty = ReceiptLayout(
    rows: [],
    contentLeft: 0,
    contentRight: 0,
    skewDegrees: 0,
  );

  /// Rows sorted top to bottom.
  final List<ReceiptRow> rows;

  /// Leftmost and rightmost de-skewed token edges. Receipts rarely fill the
  /// photo, so column positions are judged against these, not the image.
  final double contentLeft;
  final double contentRight;

  /// The skew that was removed (median line angle, degrees).
  final double skewDegrees;

  double get contentWidth => contentRight - contentLeft;

  /// [x] as a fraction of the content width (1 when the width is zero).
  double relativeX(double x) =>
      contentWidth > 0 ? (x - contentLeft) / contentWidth : 1;
}

/// Groups OCR elements into printed rows. Pure Dart.
class ReceiptRowBuilder {
  const ReceiptRowBuilder({this.overlapRatio = kRowOverlapRatio});

  final double overlapRatio;

  /// Builds the row layout for [ocr]. Elements with blank text are dropped.
  ReceiptLayout build(OcrResult ocr) {
    final skew = medianLineAngle(ocr);
    final tokens = _deskewedTokens(ocr, skew);
    if (tokens.isEmpty) return ReceiptLayout.empty;

    final rows = _groupIntoRows(tokens);
    return ReceiptLayout(
      rows: rows,
      contentLeft: tokens.map((t) => t.left).reduce(math.min),
      contentRight: tokens.map((t) => t.right).reduce(math.max),
      skewDegrees: skew,
    );
  }

  /// Median of the reported line angles in degrees, 0 when none reported.
  static double medianLineAngle(OcrResult ocr) {
    final angles = [
      for (final line in ocr.lines)
        if (line.angle != null && line.angle!.isFinite) line.angle!,
    ]..sort();
    if (angles.isEmpty) return 0;
    final mid = angles.length ~/ 2;
    return angles.length.isOdd
        ? angles[mid]
        : (angles[mid - 1] + angles[mid]) / 2;
  }

  List<ReceiptToken> _deskewedTokens(OcrResult ocr, double skewDegrees) {
    final radians = -skewDegrees * math.pi / 180;
    final cos = math.cos(radians);
    final sin = math.sin(radians);
    OcrPoint rotate(OcrPoint p) =>
        OcrPoint(p.x * cos - p.y * sin, p.x * sin + p.y * cos);

    final tokens = <ReceiptToken>[];
    for (final element in ocr.elements) {
      final text = element.text.trim();
      if (text.isEmpty) continue;
      final box = _deskewedBox(element, skewDegrees, rotate);
      tokens.add(
        ReceiptToken(
          text: text,
          left: box.left,
          top: box.top,
          right: box.right,
          bottom: box.bottom,
          imageWidth: ocr.imageWidth,
          confidence: element.confidence,
        ),
      );
    }
    return tokens;
  }

  /// The element's box with skew removed. Corner points describe the rotated
  /// quadrilateral, so rotating them back gives a tight box. Without four
  /// corner points, the axis-aligned bounding box is shrunk back to the
  /// rotated rectangle it encloses and centred on its rotated centre.
  OcrRect _deskewedBox(
    OcrElement element,
    double skewDegrees,
    OcrPoint Function(OcrPoint) rotate,
  ) {
    if (element.cornerPoints.length == 4) {
      final points = element.cornerPoints.map(rotate).toList();
      return OcrRect(
        left: points.map((p) => p.x).reduce(math.min),
        top: points.map((p) => p.y).reduce(math.min),
        right: points.map((p) => p.x).reduce(math.max),
        bottom: points.map((p) => p.y).reduce(math.max),
      );
    }
    final box = element.boundingBox;
    final center = rotate(OcrPoint(box.centerX, box.centerY));
    final size = _unrotatedSize(box.width, box.height, skewDegrees);
    return OcrRect(
      left: center.x - size.width / 2,
      top: center.y - size.height / 2,
      right: center.x + size.width / 2,
      bottom: center.y + size.height / 2,
    );
  }

  /// Solves W = w·cos + h·sin, H = w·sin + h·cos for the rectangle (w, h)
  /// whose rotation by [degrees] has bounding box (W, H). Falls back to the
  /// bounding box when the system is degenerate (angles near 45°).
  static ({double width, double height}) _unrotatedSize(
    double width,
    double height,
    double degrees,
  ) {
    final radians = degrees.abs() * math.pi / 180;
    final cos = math.cos(radians);
    final sin = math.sin(radians);
    final det = cos * cos - sin * sin;
    if (det.abs() < 0.2) return (width: width, height: height);
    final w = (width * cos - height * sin) / det;
    final h = (height * cos - width * sin) / det;
    if (w <= 0 || h <= 0) return (width: width, height: height);
    return (width: w, height: h);
  }

  List<ReceiptRow> _groupIntoRows(List<ReceiptToken> tokens) {
    final sorted = [...tokens]..sort((a, b) => a.centerY.compareTo(b.centerY));
    final bands = <_RowBand>[];
    for (final token in sorted) {
      _RowBand? best;
      var bestRatio = overlapRatio;
      for (final band in bands) {
        final ratio = band.overlapRatio(token);
        if (ratio >= bestRatio) {
          best = band;
          bestRatio = ratio;
        }
      }
      (best ?? (bands..add(_RowBand())).last).add(token);
    }
    bands.sort((a, b) => a.centerY.compareTo(b.centerY));
    return [
      for (final band in bands)
        ReceiptRow(band.tokens..sort((a, b) => a.left.compareTo(b.left))),
    ];
  }
}

/// A row being assembled. Its band is the mean top and bottom of its
/// members, so one tall or misplaced element cannot stretch it into the
/// neighbouring rows.
class _RowBand {
  final List<ReceiptToken> tokens = [];
  double _topSum = 0;
  double _bottomSum = 0;

  double get top => _topSum / tokens.length;
  double get bottom => _bottomSum / tokens.length;
  double get centerY => (top + bottom) / 2;

  void add(ReceiptToken token) {
    tokens.add(token);
    _topSum += token.top;
    _bottomSum += token.bottom;
  }

  double overlapRatio(ReceiptToken token) {
    final overlap = math.min(bottom, token.bottom) - math.max(top, token.top);
    final smaller = math.min(bottom - top, token.height);
    if (overlap <= 0 || smaller <= 0) return 0;
    return overlap / smaller;
  }
}
