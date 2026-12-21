import 'review_reason.dart';

/// How a receipt line was matched to a product, in priority order
/// (spec section 4, "Product matching").
enum MatchMethod {
  alias,
  sku,
  barcode,
  exactName,
  fuzzy,
  none;

  /// Alias and exact matches are assigned automatically; fuzzy matches are
  /// only suggestions that the owner must confirm.
  bool get isAutomatic => switch (this) {
    MatchMethod.alias ||
    MatchMethod.sku ||
    MatchMethod.barcode ||
    MatchMethod.exactName => true,
    MatchMethod.fuzzy || MatchMethod.none => false,
  };

  static MatchMethod fromName(String? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return MatchMethod.none;
  }
}

/// A product that may correspond to a receipt line.
class MatchCandidate {
  const MatchCandidate({
    required this.productId,
    required this.productName,
    required this.score,
  });

  final String productId;
  final String productName;

  /// Similarity in [0, 1]. Not money; never shown as a percentage to users.
  final double score;

  Map<String, Object?> toJson() => {
    'product_id': productId,
    'product_name': productName,
    'score': score,
  };

  static MatchCandidate? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['product_id'];
    if (id is! String) return null;
    return MatchCandidate(
      productId: id,
      productName: json['product_name'] as String? ?? '',
      score: (json['score'] as num?)?.toDouble() ?? 0,
    );
  }

  @override
  String toString() => 'MatchCandidate($productName, $score)';
}

/// Outcome of matching one receipt line against the catalog.
class ProductMatchResult {
  const ProductMatchResult({
    required this.method,
    this.productId,
    this.packSize,
    this.candidates = const [],
    this.reasons = const {},
  });

  static const unmatched = ProductMatchResult(
    method: MatchMethod.none,
    reasons: {ReviewReason.unmatched},
  );

  /// The assigned (automatic) or preselected (fuzzy) product, if any.
  final String? productId;
  final MatchMethod method;

  /// Pack size learned from an alias; null when not known.
  final int? packSize;

  /// Ranked candidates, best first. For fuzzy matches the first one is the
  /// preselected suggestion.
  final List<MatchCandidate> candidates;
  final Set<ReviewReason> reasons;

  /// True when the owner must confirm or change the product.
  bool get needsConfirmation => !method.isAutomatic;

  @override
  String toString() =>
      'ProductMatchResult($method, $productId, pack: $packSize, '
      'candidates: $candidates, reasons: $reasons)';
}
