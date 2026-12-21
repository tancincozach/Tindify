import 'review_reason.dart';

/// Where a receipt value came from (spec non-negotiable 5: never invent a
/// value). A value is read from the receipt, derived by arithmetic from read
/// values, entered by the owner, or missing.
enum FieldSource {
  read,
  derived,
  entered,
  missing;

  static FieldSource fromName(String? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return FieldSource.missing;
  }
}

/// One receipt value with its provenance and the reasons it needs review.
///
/// [T] is `int` (centavos or quantities) or `String` (text, `YYYY-MM-DD`
/// dates). Money is always integer centavos.
class ReceiptValue<T extends Object> {
  const ReceiptValue._(this.value, this.source, this.rawText, this.reasons);

  const ReceiptValue.missing({Set<ReviewReason> reasons = const {}})
    : this._(null, FieldSource.missing, null, reasons);

  const ReceiptValue.read(
    T value, {
    String? rawText,
    Set<ReviewReason> reasons = const {},
  }) : this._(value, FieldSource.read, rawText, reasons);

  /// Computed from other values; always carries [ReviewReason.derivedValue].
  ReceiptValue.derived(T value, {Set<ReviewReason> reasons = const {}})
    : this._(value, FieldSource.derived, null, {
        ...reasons,
        ReviewReason.derivedValue,
      });

  /// Typed by the owner. User-entered values carry no review reasons.
  const ReceiptValue.entered(T? value)
    : this._(
        value,
        value == null ? FieldSource.missing : FieldSource.entered,
        null,
        const {},
      );

  final T? value;
  final FieldSource source;

  /// The OCR text this value was read from, for display and debugging.
  final String? rawText;
  final Set<ReviewReason> reasons;

  bool get isMissing => value == null;

  Map<String, Object?> toJson() => {
    'value': value,
    'source': source.name,
    if (rawText != null) 'raw': rawText,
    if (reasons.isNotEmpty) 'reasons': reviewReasonsToJson(reasons),
  };

  static ReceiptValue<T> fromJson<T extends Object>(Object? json) {
    if (json is! Map) return ReceiptValue<T>.missing();
    final raw = json['value'];
    final value = raw is T ? raw : null;
    final source = value == null
        ? FieldSource.missing
        : FieldSource.fromName(json['source'] as String?);
    return ReceiptValue<T>._(
      value,
      source,
      json['raw'] as String?,
      reviewReasonsFromJson(json['reasons']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReceiptValue<T> &&
      other.value == value &&
      other.source == source &&
      other.rawText == rawText &&
      other.reasons.length == reasons.length &&
      other.reasons.containsAll(reasons);

  @override
  int get hashCode =>
      Object.hash(value, source, rawText, Object.hashAllUnordered(reasons));

  @override
  String toString() => 'ReceiptValue($value, ${source.name}, $reasons)';
}

/// One item row reconstructed from the receipt.
class ParsedReceiptLine {
  const ParsedReceiptLine({
    required this.description,
    this.quantity = const ReceiptValue.missing(),
    this.unitPriceCentavos = const ReceiptValue.missing(),
    this.lineTotalCentavos = const ReceiptValue.missing(),
    this.code,
    this.reasons = const {},
    this.ocrConfidence,
  });

  /// Description exactly as printed (after whitespace cleanup only). Digit
  /// normalization is never applied to descriptions.
  final String description;

  /// Receipt quantity (purchased units, not stock units). Integer.
  final ReceiptValue<int> quantity;
  final ReceiptValue<int> unitPriceCentavos;

  /// The authoritative amount paid for the line.
  final ReceiptValue<int> lineTotalCentavos;

  /// A SKU or barcode printed on the line, if one was recognized.
  final String? code;

  /// Line-level reasons (arithmeticMismatch, zeroPrice, lowOcrConfidence...).
  /// Field-level reasons live on the fields themselves.
  final Set<ReviewReason> reasons;

  /// Lowest ML Kit confidence among the row's elements, when reported.
  final double? ocrConfidence;

  /// Every reason on the line and its fields.
  Set<ReviewReason> get allReasons => {
    ...reasons,
    ...quantity.reasons,
    ...unitPriceCentavos.reasons,
    ...lineTotalCentavos.reasons,
  };

  @override
  String toString() =>
      'ParsedReceiptLine($description, qty: ${quantity.value}, '
      'unit: ${unitPriceCentavos.value}, total: ${lineTotalCentavos.value}, '
      'reasons: $allReasons)';
}

/// Result of parsing one receipt's OCR output. Pure data, no Flutter types.
class ParsedReceipt {
  const ParsedReceipt({
    this.supplierName = const ReceiptValue.missing(),
    this.receiptNumber = const ReceiptValue.missing(),
    this.receiptDate = const ReceiptValue.missing(),
    this.subtotalCentavos = const ReceiptValue.missing(),
    this.discountCentavos = const ReceiptValue.missing(),
    this.taxCentavos = const ReceiptValue.missing(),
    this.totalCentavos = const ReceiptValue.missing(),
    this.vatableSalesCentavos = const ReceiptValue.missing(),
    this.vatExemptSalesCentavos = const ReceiptValue.missing(),
    this.zeroRatedSalesCentavos = const ReceiptValue.missing(),
    this.exclusiveVatCentavos = 0,
    this.lines = const [],
    this.reasons = const {},
  });

  final ReceiptValue<String> supplierName;
  final ReceiptValue<String> receiptNumber;

  /// Date without time, `YYYY-MM-DD`.
  final ReceiptValue<String> receiptDate;
  final ReceiptValue<int> subtotalCentavos;

  /// Receipt-level discount as a positive amount.
  final ReceiptValue<int> discountCentavos;

  /// VAT amount printed on the receipt.
  final ReceiptValue<int> taxCentavos;
  final ReceiptValue<int> totalCentavos;

  // Informational VAT breakdown (not additions).
  final ReceiptValue<int> vatableSalesCentavos;
  final ReceiptValue<int> vatExemptSalesCentavos;
  final ReceiptValue<int> zeroRatedSalesCentavos;

  /// VAT that the arithmetic shows was added on top of line prices; zero when
  /// prices are VAT-inclusive (the normal case).
  final int exclusiveVatCentavos;
  final List<ParsedReceiptLine> lines;

  /// Receipt-level reasons (totalMismatch, ambiguousDate, futureDate,
  /// missingDate, vatAddedOnTop...).
  final Set<ReviewReason> reasons;
}
