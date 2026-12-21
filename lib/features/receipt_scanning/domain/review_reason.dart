/// Why a receipt field or line needs the owner's attention.
///
/// The review UI never shows a single numeric confidence; it lists these
/// reasons in plain language instead (spec section 4, "Review status").
enum ReviewReason {
  /// quantity × unit price differs from the line total by more than 1 centavo.
  arithmeticMismatch,

  /// The value was computed from other read values, not read directly.
  derivedValue,
  missingQuantity,
  missingUnitPrice,
  missingLineTotal,

  /// ML Kit reported a low recognition confidence (only when it reported one).
  lowOcrConfidence,

  /// Look-alike letters were turned into digits (O→0, l→1, S→5, B→8, ...).
  normalizedDigits,

  /// The product is a fuzzy suggestion and must be confirmed.
  fuzzyMatch,

  /// More than one product is a plausible match.
  multipleCandidates,
  unmatched,

  /// A free-goods line (line total of zero).
  zeroPrice,

  /// An all-numeric date that reads two ways; month-first was used.
  ambiguousDate,
  futureDate,

  /// The receipt has no readable date.
  missingDate,

  /// Sum of lines does not agree with the printed subtotal or total.
  totalMismatch,

  /// Another purchase looks like the same paper receipt.
  possibleDuplicate,

  /// The arithmetic shows VAT was added on top of the line prices.
  vatAddedOnTop,

  /// A learned alias points at a product that is archived.
  aliasProductArchived;

  static ReviewReason? fromName(String name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}

Set<ReviewReason> reviewReasonsFromJson(Object? json) {
  if (json is! List) return <ReviewReason>{};
  return {
    for (final name in json)
      if (name is String && ReviewReason.fromName(name) != null)
        ReviewReason.fromName(name)!,
  };
}

List<String> reviewReasonsToJson(Set<ReviewReason> reasons) => [
  for (final r in ReviewReason.values)
    if (reasons.contains(r)) r.name,
];
