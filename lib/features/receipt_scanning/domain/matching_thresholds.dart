/// Every threshold and weight used to match receipt lines to products
/// (spec section 4, "Product matching"), kept in one place.
///
/// **All values are UNCALIBRATED starting values.** They were chosen by
/// reasoning about a small set of synthetic receipt descriptions (truncated
/// POS text such as `NESC CLSC 25G`, unit spellings, look-alike sizes), not
/// measured against real receipts. Recalibrate them once real receipts and the
/// owners' corrections are available.
///
/// Scores are similarities in `[0, 1]`, not money.
abstract final class MatchingThresholds {
  // ---------------------------------------------------------------------------
  // Result-level thresholds.
  // ---------------------------------------------------------------------------

  /// Minimum line-to-product score for a product to be offered as a fuzzy
  /// suggestion. Below it the line is unmatched. Uncalibrated.
  static const double fuzzySuggestionMinimum = 0.6;

  /// The line is flagged `multipleCandidates` when the second-best candidate
  /// is within this margin of the best one. Uncalibrated.
  static const double multipleCandidatesMargin = 0.1;

  /// The second-best candidate must also score at least this much before the
  /// line is flagged `multipleCandidates`. Uncalibrated.
  static const double multipleCandidatesSecondMinimum = fuzzySuggestionMinimum;

  /// Lower bar used by the "create new product" screen to show possible
  /// duplicates before the owner creates a product. Uncalibrated.
  static const double nearMatchMinimum = 0.45;

  /// Minimum fuzzy score for a product to appear in the product picker search
  /// when the query is not a substring of its name. Uncalibrated.
  static const double searchMinimum = 0.5;

  /// Most candidates kept on a match result. Uncalibrated.
  static const int maxCandidates = 5;

  /// Default number of near matches returned. Uncalibrated.
  static const int defaultNearMatchLimit = 5;

  /// Default number of product picker search results. Uncalibrated.
  static const int defaultSearchLimit = 30;

  // ---------------------------------------------------------------------------
  // Line-to-product score: weighted coverage of both token lists.
  // ---------------------------------------------------------------------------

  /// Weight of "how much of the receipt description is explained by the
  /// product name". Uncalibrated; with [productCoverageWeight] sums to 1.
  static const double queryCoverageWeight = 0.6;

  /// Weight of "how much of the product name appears on the receipt", which
  /// penalizes products with extra words. Uncalibrated.
  static const double productCoverageWeight = 0.4;

  // ---------------------------------------------------------------------------
  // Token-to-token similarity.
  // ---------------------------------------------------------------------------

  /// Shortest token treated as a truncation (`nesc` → `nescafe`) or an
  /// abbreviation (`clsc` → `classic`). Uncalibrated.
  static const int minAbbreviationLength = 3;

  /// Score of a prefix truncation is `prefixBase + prefixLengthBonus × ratio`
  /// where ratio is short length / long length. Uncalibrated.
  static const double prefixBase = 0.75;

  /// See [prefixBase]. Uncalibrated.
  static const double prefixLengthBonus = 0.25;

  /// Score of an in-order abbreviation (same first letter, letters appear in
  /// order) is `subsequenceBase + subsequenceLengthBonus × ratio`.
  /// Uncalibrated.
  static const double subsequenceBase = 0.6;

  /// See [subsequenceBase]. Uncalibrated.
  static const double subsequenceLengthBonus = 0.3;

  /// Score of an initialism matching consecutive product words
  /// (`lm` → `lucky me`). Uncalibrated.
  static const double acronymScore = 0.8;

  /// Longest receipt token tried as an initialism. Uncalibrated.
  static const int maxAcronymLength = 4;

  /// Score when one side has a bare number and the other the same number with
  /// a unit (`155` vs `155g`). Different sizes always score 0. Uncalibrated.
  static const double bareNumberScore = 0.7;

  /// Edit-distance similarity (1 − distance / longer length) below this counts
  /// as no similarity, so short unrelated words do not add noise.
  /// Uncalibrated.
  static const double minimumEditSimilarity = 0.6;

  // ---------------------------------------------------------------------------
  // Product picker search.
  // ---------------------------------------------------------------------------

  /// Normalized name starts with the query. Uncalibrated.
  static const double searchStartsWithScore = 0.95;

  /// A word in the normalized name starts with the query. Uncalibrated.
  static const double searchWordPrefixScore = 0.9;

  /// The query appears anywhere inside the normalized name. Uncalibrated.
  static const double searchContainsScore = 0.8;

  // ---------------------------------------------------------------------------
  // Codes printed inside a description.
  // ---------------------------------------------------------------------------

  /// A description token is tried as a SKU or barcode only if it contains a
  /// digit and has at least this many characters, so sizes such as `25G` do
  /// not collide with short SKUs. Uncalibrated.
  static const int minDescriptionCodeLength = 4;
}
