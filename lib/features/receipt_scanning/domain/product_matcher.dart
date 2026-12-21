import 'dart:math' as math;

import '../../purchases/domain/alias_normalization.dart';
import 'matching_thresholds.dart';
import 'product_match.dart';
import 'product_name_normalizer.dart';
import 'review_reason.dart';

/// A catalog product as the matcher sees it.
class MatchableProduct {
  /// Creates a catalog entry. [barcodes] should hold only active units'
  /// barcodes; archived products are kept so stale aliases can be detected.
  const MatchableProduct({
    required this.id,
    required this.name,
    this.sku,
    this.barcodes = const [],
    this.archived = false,
  });

  final String id;
  final String name;
  final String? sku;
  final List<String> barcodes;
  final bool archived;
}

/// A learned supplier alias: receipt description → product and pack size.
class LearnedAlias {
  /// [descriptionKey] is a key produced by `normalizeAliasKey` (it is
  /// re-normalized defensively, which is idempotent).
  const LearnedAlias({
    required this.descriptionKey,
    required this.productId,
    this.packSize = 1,
  });

  final String descriptionKey;
  final String productId;
  final int packSize;
}

/// Matches receipt lines to catalog products for one supplier
/// (spec section 4, "Product matching").
///
/// Pure Dart and immutable: build one per review session with
/// `ProductMatchingService.loadMatcher`, then call [match] for every line.
/// Archived products are never matched, suggested or searched.
class ProductMatcher {
  /// Indexes [products] and [aliases]. When two aliases share a key the first
  /// one wins, so pass them most recently used first.
  ProductMatcher({
    required Iterable<MatchableProduct> products,
    Iterable<LearnedAlias> aliases = const [],
  }) {
    for (final product in products) {
      final entry = _Entry(product);
      _byId[product.id] = entry;
      if (product.archived) continue;
      _active.add(entry);
      _addTo(_byName, entry.normalizedName, entry);
      final sku = product.sku == null ? '' : normalizeCode(product.sku!);
      _addTo(_bySku, sku, entry);
      for (final barcode in product.barcodes) {
        _addTo(_byBarcode, normalizeCode(barcode), entry);
      }
    }
    _active.sort(_Entry.compareByName);
    for (final alias in aliases) {
      _aliases.putIfAbsent(
        normalizeAliasKey(alias.descriptionKey),
        () => alias,
      );
    }
  }

  final Map<String, _Entry> _byId = {};
  final List<_Entry> _active = [];
  final Map<String, List<_Entry>> _byName = {};
  final Map<String, List<_Entry>> _bySku = {};
  final Map<String, List<_Entry>> _byBarcode = {};
  final Map<String, LearnedAlias> _aliases = {};

  /// Matches one receipt line. Order: learned alias → exact SKU or barcode
  /// ([code], or a code-like token printed in [description]) → exact
  /// normalized name → fuzzy suggestion → unmatched.
  ///
  /// An alias pointing at an archived or missing product is ignored and the
  /// result carries [ReviewReason.aliasProductArchived].
  ProductMatchResult match({required String description, String? code}) {
    final reasons = <ReviewReason>{};
    final aliasResult = _matchAlias(description, reasons);
    if (aliasResult != null) return aliasResult;
    final result =
        _matchCode(description, code) ??
        _matchExactName(description) ??
        _matchFuzzy(description);
    return reasons.isEmpty ? result : _withReasons(result, reasons);
  }

  /// Active products similar to [query], best first, scoring at least
  /// [MatchingThresholds.nearMatchMinimum]. Shown before "create new product"
  /// so the owner does not create a duplicate.
  List<MatchCandidate> nearMatches(
    String query, {
    int limit = MatchingThresholds.defaultNearMatchLimit,
  }) {
    final tokens = productNameTokens(query);
    if (tokens.isEmpty) return const [];
    return _rank(
      (entry) => _lineScore(tokens, entry.tokens),
      minimum: MatchingThresholds.nearMatchMinimum,
      limit: limit,
    );
  }

  /// Product picker search over active products, best first. Substring and
  /// word-prefix hits on the normalized name rank highest, an exact SKU or
  /// barcode scores 1, otherwise a fuzzy score of at least
  /// [MatchingThresholds.searchMinimum] is required. An empty query returns
  /// products alphabetically (score 0).
  List<MatchCandidate> search(
    String query, {
    int limit = MatchingThresholds.defaultSearchLimit,
  }) {
    if (limit <= 0) return const [];
    final tokens = productNameTokens(query);
    if (tokens.isEmpty) {
      return [for (final entry in _active.take(limit)) entry.candidate(0)];
    }
    final normalized = tokens.join(' ');
    final code = normalizeCode(query);
    return _rank(
      (entry) => _searchScore(normalized, tokens, code, entry),
      minimum: MatchingThresholds.searchMinimum,
      limit: limit,
    );
  }

  ProductMatchResult? _matchAlias(
    String description,
    Set<ReviewReason> reasons,
  ) {
    final alias = _aliases[normalizeAliasKey(description)];
    if (alias == null) return null;
    final entry = _byId[alias.productId];
    if (entry == null || entry.product.archived) {
      reasons.add(ReviewReason.aliasProductArchived);
      return null;
    }
    return ProductMatchResult(
      method: MatchMethod.alias,
      productId: entry.product.id,
      packSize: alias.packSize,
      candidates: [entry.candidate(1)],
    );
  }

  ProductMatchResult? _matchCode(String description, String? code) {
    final codes = [
      if (code != null && normalizeCode(code).isNotEmpty) normalizeCode(code),
      ..._codeTokens(description),
    ];
    for (final key in codes) {
      final result =
          _exact(_bySku[key], MatchMethod.sku) ??
          _exact(_byBarcode[key], MatchMethod.barcode);
      if (result != null) return result;
    }
    return null;
  }

  ProductMatchResult? _matchExactName(String description) {
    final name = normalizeProductName(description);
    if (name.isEmpty) return null;
    return _exact(_byName[name], MatchMethod.exactName);
  }

  /// One hit → automatic [method]; several hits → the owner must choose.
  ProductMatchResult? _exact(List<_Entry>? hits, MatchMethod method) {
    if (hits == null || hits.isEmpty) return null;
    final unique = {for (final e in hits) e.product.id: e}.values.toList()
      ..sort(_Entry.compareByName);
    if (unique.length == 1) {
      return ProductMatchResult(
        method: method,
        productId: unique.single.product.id,
        candidates: [unique.single.candidate(1)],
      );
    }
    final candidates = [
      for (final e in unique.take(MatchingThresholds.maxCandidates))
        e.candidate(1),
    ];
    return ProductMatchResult(
      method: MatchMethod.fuzzy,
      productId: candidates.first.productId,
      candidates: candidates,
      reasons: const {ReviewReason.fuzzyMatch, ReviewReason.multipleCandidates},
    );
  }

  ProductMatchResult _matchFuzzy(String description) {
    final tokens = productNameTokens(description);
    if (tokens.isEmpty) return ProductMatchResult.unmatched;
    final candidates = _rank(
      (entry) => _lineScore(tokens, entry.tokens),
      minimum: MatchingThresholds.fuzzySuggestionMinimum,
      limit: MatchingThresholds.maxCandidates,
    );
    if (candidates.isEmpty) return ProductMatchResult.unmatched;
    return ProductMatchResult(
      method: MatchMethod.fuzzy,
      productId: candidates.first.productId,
      candidates: candidates,
      reasons: {
        ReviewReason.fuzzyMatch,
        if (_isAmbiguous(candidates)) ReviewReason.multipleCandidates,
      },
    );
  }

  List<MatchCandidate> _rank(
    double Function(_Entry entry) score, {
    required double minimum,
    required int limit,
  }) {
    if (limit <= 0) return const [];
    final scored = <(_Entry, double)>[];
    for (final entry in _active) {
      final value = score(entry);
      if (value >= minimum) scored.add((entry, value));
    }
    // _active is already in name order and List.sort is not stable, so the
    // name order is restated as the tie-breaker.
    scored.sort((a, b) {
      final byScore = b.$2.compareTo(a.$2);
      return byScore != 0 ? byScore : _Entry.compareByName(a.$1, b.$1);
    });
    return [for (final (e, s) in scored.take(limit)) e.candidate(s)];
  }

  double _searchScore(
    String normalizedQuery,
    List<String> queryTokens,
    String code,
    _Entry entry,
  ) {
    final name = entry.normalizedName;
    if (name == normalizedQuery) return 1;
    if (code.isNotEmpty && entry.codes.contains(code)) return 1;
    if (name.startsWith(normalizedQuery)) {
      return MatchingThresholds.searchStartsWithScore;
    }
    if (name.contains(' $normalizedQuery')) {
      return MatchingThresholds.searchWordPrefixScore;
    }
    if (name.contains(normalizedQuery)) {
      return MatchingThresholds.searchContainsScore;
    }
    // A short typed query should not be penalized for the words it omits, so
    // only query coverage counts here.
    return _coverage(queryTokens, entry.tokens).query;
  }

  static bool _isAmbiguous(List<MatchCandidate> candidates) {
    if (candidates.length < 2) return false;
    final best = candidates[0].score;
    final second = candidates[1].score;
    return second >= MatchingThresholds.multipleCandidatesSecondMinimum &&
        best - second <= MatchingThresholds.multipleCandidatesMargin;
  }

  static ProductMatchResult _withReasons(
    ProductMatchResult result,
    Set<ReviewReason> extra,
  ) => ProductMatchResult(
    method: result.method,
    productId: result.productId,
    packSize: result.packSize,
    candidates: result.candidates,
    reasons: {...result.reasons, ...extra},
  );

  static void _addTo(Map<String, List<_Entry>> map, String key, _Entry entry) {
    if (key.isEmpty) return;
    (map[key] ??= []).add(entry);
  }

  /// Code-like tokens of a description: contain a digit, are long enough and
  /// are not a size such as `155G`.
  static Iterable<String> _codeTokens(String description) sync* {
    for (final raw in description.split(RegExp(r'\s+'))) {
      final code = normalizeCode(raw);
      if (code.length < MatchingThresholds.minDescriptionCodeLength) continue;
      if (!code.contains(RegExp(r'\d'))) continue;
      final tokens = productNameTokens(raw);
      if (tokens.length == 1 && isMeasureToken(tokens.single)) continue;
      yield code;
    }
  }
}

class _Entry {
  factory _Entry(MatchableProduct product) {
    final tokens = productNameTokens(product.name);
    final codes = {
      if (product.sku != null) normalizeCode(product.sku!),
      for (final barcode in product.barcodes) normalizeCode(barcode),
    }..remove('');
    return _Entry._(product, tokens, tokens.join(' '), codes);
  }

  _Entry._(this.product, this.tokens, this.normalizedName, this.codes);

  final MatchableProduct product;
  final List<String> tokens;
  final String normalizedName;

  /// Normalized SKU and active barcodes, for the picker search.
  final Set<String> codes;

  MatchCandidate candidate(double score) => MatchCandidate(
    productId: product.id,
    productName: product.name,
    score: score,
  );

  static int compareByName(_Entry a, _Entry b) {
    final byName = a.product.name.toLowerCase().compareTo(
      b.product.name.toLowerCase(),
    );
    return byName != 0 ? byName : a.product.id.compareTo(b.product.id);
  }
}

// -----------------------------------------------------------------------------
// Scoring.
// -----------------------------------------------------------------------------

/// Weighted coverage of the receipt tokens and the product tokens.
double _lineScore(List<String> query, List<String> product) {
  if (query.isEmpty || product.isEmpty) return 0;
  final coverage = _coverage(query, product);
  return MatchingThresholds.queryCoverageWeight * coverage.query +
      MatchingThresholds.productCoverageWeight * coverage.product;
}

/// For every token, its best similarity on the other side, averaged.
({double query, double product}) _coverage(
  List<String> query,
  List<String> product,
) {
  if (query.isEmpty || product.isEmpty) return (query: 0, product: 0);
  final queryBest = List<double>.filled(query.length, 0);
  final productBest = List<double>.filled(product.length, 0);
  for (var i = 0; i < query.length; i++) {
    for (var j = 0; j < product.length; j++) {
      final s = _tokenSimilarity(query[i], product[j]);
      queryBest[i] = math.max(queryBest[i], s);
      productBest[j] = math.max(productBest[j], s);
    }
  }
  _applyAcronyms(query, product, queryBest, productBest);
  return (query: _average(queryBest), product: _average(productBest));
}

/// Lets a short receipt token match the initials of consecutive product
/// words: `lm` → `lucky me`.
void _applyAcronyms(
  List<String> query,
  List<String> product,
  List<double> queryBest,
  List<double> productBest,
) {
  const score = MatchingThresholds.acronymScore;
  for (var i = 0; i < query.length; i++) {
    final token = query[i];
    if (token.length < 2 ||
        token.length > MatchingThresholds.maxAcronymLength ||
        numberPart(token) != null ||
        queryBest[i] >= score) {
      continue;
    }
    for (var start = 0; start + token.length <= product.length; start++) {
      final words = product.sublist(start, start + token.length);
      if (words.any((w) => numberPart(w) != null)) continue;
      if (words.map((w) => w[0]).join() != token) continue;
      queryBest[i] = score;
      for (var j = start; j < start + token.length; j++) {
        productBest[j] = math.max(productBest[j], score);
      }
      break;
    }
  }
}

/// Similarity of two normalized tokens in [0, 1].
double _tokenSimilarity(String a, String b) {
  if (a == b) return 1;
  final numberA = numberPart(a);
  final numberB = numberPart(b);
  if (numberA != null || numberB != null) {
    // Sizes must agree exactly; 25g is never 50g.
    final bareVsMeasure = isNumberToken(a) != isNumberToken(b);
    return numberA == numberB && bareVsMeasure
        ? MatchingThresholds.bareNumberScore
        : 0;
  }
  final aIsShorter = a.length <= b.length;
  final short = aIsShorter ? a : b;
  final long = aIsShorter ? b : a;
  final ratio = short.length / long.length;
  var best = _editSimilarity(a, b);
  if (best < MatchingThresholds.minimumEditSimilarity) best = 0;
  if (short.length >= MatchingThresholds.minAbbreviationLength) {
    if (long.startsWith(short)) {
      best = math.max(
        best,
        MatchingThresholds.prefixBase +
            MatchingThresholds.prefixLengthBonus * ratio,
      );
    } else if (short[0] == long[0] && _isSubsequence(short, long)) {
      best = math.max(
        best,
        MatchingThresholds.subsequenceBase +
            MatchingThresholds.subsequenceLengthBonus * ratio,
      );
    }
  }
  return best;
}

bool _isSubsequence(String short, String long) {
  var i = 0;
  for (var j = 0; j < long.length && i < short.length; j++) {
    if (short.codeUnitAt(i) == long.codeUnitAt(j)) i++;
  }
  return i == short.length;
}

/// 1 − Levenshtein distance / longer length.
double _editSimilarity(String a, String b) {
  final longer = math.max(a.length, b.length);
  if (longer == 0) return 1;
  var previous = List<int>.generate(b.length + 1, (j) => j);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      current[j] = math.min(
        math.min(current[j - 1] + 1, previous[j] + 1),
        previous[j - 1] + cost,
      );
    }
    previous = current;
  }
  return 1 - previous[b.length] / longer;
}

double _average(List<double> values) =>
    values.isEmpty ? 0 : values.reduce((a, b) => a + b) / values.length;
