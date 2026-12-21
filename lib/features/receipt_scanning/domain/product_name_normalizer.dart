/// Normalization of product names and receipt descriptions for matching
/// (spec section 5, Phase 4).
///
/// Rules, applied in order:
/// 1. Lowercase and fold common Latin diacritics (`é` → `e`, `ñ` → `n`).
/// 2. Drop thousands separators inside numbers (`1,000` → `1000`).
/// 3. Split into runs of letters and runs of digits (a decimal point between
///    digits is kept); every other character is a separator. `155G`,
///    `155 g` and `155-g` all give `155`, `g`.
/// 4. Canonicalize numbers: no leading zeros, no trailing decimal zeros
///    (`025` → `25`, `1.50` → `1.5`, `2.0` → `2`).
/// 5. A number directly followed by a unit spelling is merged into one
///    measure token with the canonical unit: `155 grams` → `155g`,
///    `1 ltr` → `1l`, `72s` / `72 pcs` → `72pc`, `6 packs` → `6pk`.
///    Unit words are only rewritten after a number, so a lone `s` or `l`
///    stays as it is.
///
/// This is deliberately not the alias key; learned aliases use
/// `normalizeAliasKey` so their writes and lookups agree.
library;

/// Canonical unit for each accepted spelling (lowercase, diacritics folded).
const Map<String, String> unitSpellings = {
  // Mass.
  'g': 'g', 'gm': 'g', 'gms': 'g', 'gr': 'g', 'grm': 'g', 'grms': 'g',
  'gram': 'g', 'grams': 'g', 'gramo': 'g', 'gramos': 'g',
  'kg': 'kg', 'kgs': 'kg', 'kilo': 'kg', 'kilos': 'kg',
  'kilogram': 'kg', 'kilograms': 'kg',
  'mg': 'mg', 'mgs': 'mg', 'milligram': 'mg', 'milligrams': 'mg',
  'oz': 'oz', 'ozs': 'oz', 'ounce': 'oz', 'ounces': 'oz',
  // Volume.
  'ml': 'ml', 'mls': 'ml', 'milliliter': 'ml', 'milliliters': 'ml',
  'millilitre': 'ml', 'millilitres': 'ml',
  'l': 'l', 'lt': 'l', 'lts': 'l', 'ltr': 'l', 'ltrs': 'l',
  'liter': 'l', 'liters': 'l', 'litre': 'l', 'litres': 'l',
  // Count.
  'pc': 'pc', 'pcs': 'pc', 's': 'pc', 'pce': 'pc', 'pces': 'pc',
  'piece': 'pc', 'pieces': 'pc',
  // Packs.
  'pk': 'pk', 'pks': 'pk', 'pck': 'pk', 'pcks': 'pk', 'pak': 'pk',
  'pack': 'pk', 'packs': 'pk',
};

const Map<String, String> _diacritics = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ñ': 'n',
  'ç': 'c',
};

final RegExp _thousands = RegExp(r'(\d),(\d{3})(?!\d)');
final RegExp _rawToken = RegExp(r'\d+(?:\.\d+)?|[a-z]+');
final RegExp _number = RegExp(r'^\d+(?:\.\d+)?$');
final RegExp _measure = RegExp(r'^(\d+(?:\.\d+)?)([a-z]+)$');

/// Matching tokens of [value] following the rules in this library's
/// documentation. Returns an empty list when nothing alphanumeric remains.
List<String> productNameTokens(String value) {
  final raw = _rawToken
      .allMatches(_dropThousandsSeparators(_fold(value.toLowerCase())))
      .map((m) => m[0]!)
      .toList();
  final tokens = <String>[];
  for (var i = 0; i < raw.length; i++) {
    final token = raw[i];
    if (!_number.hasMatch(token)) {
      tokens.add(token);
      continue;
    }
    final number = _canonicalNumber(token);
    final unit = i + 1 < raw.length ? unitSpellings[raw[i + 1]] : null;
    if (unit == null) {
      tokens.add(number);
    } else {
      tokens.add('$number$unit');
      i++;
    }
  }
  return tokens;
}

/// The normalized name: [productNameTokens] joined by single spaces. Two
/// names are an "exact normalized" match when these strings are equal.
String normalizeProductName(String value) => productNameTokens(value).join(' ');

/// True when [token] is a normalized number (`155`, `1.5`).
bool isNumberToken(String token) => _number.hasMatch(token);

/// True when [token] is a normalized number-with-unit (`155g`, `72pc`).
bool isMeasureToken(String token) {
  final match = _measure.firstMatch(token);
  return match != null && unitSpellings.containsValue(match[2]);
}

/// The number part of a number or measure token, or null for words.
String? numberPart(String token) {
  if (_number.hasMatch(token)) return token;
  final match = _measure.firstMatch(token);
  return match == null ? null : match[1];
}

/// Key used to compare SKUs and barcodes: uppercase letters and digits only.
String normalizeCode(String value) =>
    value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

String _fold(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_diacritics[char] ?? char);
  }
  return buffer.toString();
}

String _dropThousandsSeparators(String value) {
  var current = value;
  while (true) {
    final next = current.replaceAllMapped(_thousands, (m) => '${m[1]}${m[2]}');
    if (next == current) return current;
    current = next;
  }
}

String _canonicalNumber(String token) {
  final parts = token.split('.');
  final whole = parts[0].replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (parts.length == 1) return whole;
  final fraction = parts[1].replaceFirst(RegExp(r'0+$'), '');
  return fraction.isEmpty ? whole : '$whole.$fraction';
}
