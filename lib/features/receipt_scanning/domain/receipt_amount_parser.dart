/// Parses printed receipt amounts straight to integer centavos.
///
/// Spec non-negotiable 4: no `double` touches money, not even as an
/// intermediate. Every amount is assembled from its digit strings.
library;

/// One amount read from a receipt token.
class ParsedAmount {
  const ParsedAmount({
    required this.centavos,
    required this.rawText,
    this.normalizedDigits = false,
    this.hasDecimals = false,
    this.hasCurrency = false,
    this.hasThousandsSeparator = false,
    this.isNegative = false,
    this.taxFlag,
  });

  /// Signed amount in centavos.
  final int centavos;

  /// The token exactly as it was passed in.
  final String rawText;

  /// True when look-alike letters were turned into digits (O→0, l→1, S→5...)
  /// or a decimal comma was read as a decimal point. The caller must add
  /// `ReviewReason.normalizedDigits` to the field.
  final bool normalizedDigits;

  /// Printed with a decimal point (`12.50`, `12.5`).
  final bool hasDecimals;

  /// Printed with a currency marker (`₱`, `P`, `PHP`, `Php`).
  final bool hasCurrency;

  /// Printed with thousands commas (`1,250.00`).
  final bool hasThousandsSeparator;

  /// Printed as negative (`-50.00`, `50.00-` or `(50.00)`).
  final bool isNegative;

  /// Trailing single-letter tax flag (`V`, `X`, `Z`, `E`, `T`, `N`), upper
  /// case, when one was printed.
  final String? taxFlag;

  /// A bare positive whole number such as `24`: the only shape that may be
  /// read as a quantity.
  bool get isPlainInteger =>
      !hasDecimals &&
      !hasCurrency &&
      !hasThousandsSeparator &&
      !isNegative &&
      !normalizedDigits &&
      taxFlag == null;

  /// The whole-number value when [isPlainInteger], otherwise null.
  int? get plainIntegerValue => isPlainInteger ? centavos ~/ 100 : null;

  @override
  String toString() =>
      'ParsedAmount($centavos, raw: $rawText, normalized: $normalizedDigits)';
}

/// Amount parsing for receipt tokens. Pure Dart.
abstract final class ReceiptAmountParser {
  /// Longest token considered an amount; longer strings are not amounts.
  static const int maxTokenLength = 24;

  /// Most integer (peso) digits accepted. Keeps values well inside the
  /// 53-bit safe-integer range on every platform.
  static const int maxPesoDigits = 11;

  /// Single-letter VAT/tax flags printed after amounts on PH receipts
  /// (V = vatable, X/E = exempt, Z = zero-rated, T = taxable, N = non-vat).
  static const String taxFlagLetters = 'VXZETN';

  /// Look-alike characters read as digits, used only when the caller has
  /// already classified the token as numeric by its position.
  static const Map<String, String> lookAlikeDigits = {
    'O': '0',
    'o': '0',
    'Q': '0',
    'l': '1',
    'I': '1',
    'i': '1',
    '|': '1',
    '!': '1',
    'Z': '2',
    'z': '2',
    'S': '5',
    's': '5',
    'B': '8',
  };

  static final RegExp _currencyPrefix = RegExp(r'^(?:₱|PHP|Php|php|P)\s*');
  static final RegExp _flagWithSpace = RegExp(r'^(.*\S)\s+([A-Za-z])$');
  static final RegExp _flagAfterCents = RegExp(r'^(.*\.\d{2})([A-Za-z])$');
  static final RegExp _flagAfterDigit = RegExp(r'^(.*\d)([A-Za-z])$');
  static final RegExp _decimalComma = RegExp(r'^\d{1,3}(?:,\d{3})*,\d{2}$');
  static final RegExp _amountBody = RegExp(
    r'^(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{1,2}))?$',
  );
  static final RegExp _asciiDigit = RegExp(r'\d');

  /// Parses [text] to centavos, or returns null when it is not an amount.
  ///
  /// Accepts currency prefixes (`₱`, `P`, `PHP`, `Php`, with or without a
  /// space), thousands commas, whole numbers (`850` → 85000), one or two
  /// decimals, a trailing single-letter tax flag, and negatives written as a
  /// leading `-`, a trailing `-` or parentheses.
  ///
  /// When [normalizeDigits] is true, look-alike letters inside the number are
  /// read as digits (see [lookAlikeDigits]) and a decimal comma (`120,50`) is
  /// read as a decimal point; the result then reports
  /// [ParsedAmount.normalizedDigits]. Pass true only for tokens that sit in a
  /// numeric position (for example the right-aligned amount column), never
  /// for description text.
  static ParsedAmount? parse(String text, {bool normalizeDigits = false}) {
    final raw = text.trim();
    if (raw.isEmpty || raw.length > maxTokenLength) return null;

    var s = raw.replaceAll(RegExp(r'\s+'), ' ');
    var negative = false;

    if (s.startsWith('(') && s.endsWith(')') && s.length > 2) {
      negative = true;
      s = s.substring(1, s.length - 1).trim();
    }
    (s, negative) = _stripTrailingMinus(s, negative);

    final flagged = _stripTaxFlag(s, normalizeDigits: normalizeDigits);
    s = flagged.body;
    (s, negative) = _stripTrailingMinus(s, negative);
    (s, negative) = _stripLeadingMinus(s, negative);

    var hasCurrency = false;
    final currency = _currencyPrefix.firstMatch(s);
    if (currency != null) {
      hasCurrency = true;
      s = s.substring(currency.end);
      (s, negative) = _stripLeadingMinus(s, negative);
    }
    if (s.isEmpty) return null;

    var normalized = false;
    if (normalizeDigits) {
      final result = _normalize(s);
      s = result.body;
      normalized = result.changed;
    }

    final match = _amountBody.firstMatch(s);
    if (match == null) return null;
    final integerDigits = match.group(1)!.replaceAll(',', '');
    if (integerDigits.length > maxPesoDigits) return null;
    final fraction = match.group(2);
    final cents = fraction == null ? 0 : int.parse(fraction.padRight(2, '0'));
    final magnitude = int.parse(integerDigits) * 100 + cents;

    return ParsedAmount(
      centavos: negative ? -magnitude : magnitude,
      rawText: raw,
      normalizedDigits: normalized,
      hasDecimals: fraction != null,
      hasCurrency: hasCurrency,
      hasThousandsSeparator: match.group(1)!.contains(','),
      isNegative: negative,
      taxFlag: flagged.flag,
    );
  }

  static (String, bool) _stripTrailingMinus(String s, bool negative) {
    if (s.length > 1 && s.endsWith('-')) {
      return (s.substring(0, s.length - 1).trim(), true);
    }
    return (s, negative);
  }

  static (String, bool) _stripLeadingMinus(String s, bool negative) {
    if (s.length > 1 && s.startsWith('-')) {
      return (s.substring(1).trim(), true);
    }
    return (s, negative);
  }

  /// Removes a trailing tax flag letter. Without a space before it, the
  /// letter counts as a flag only after a two-decimal amount, or after any
  /// digit when digits are not being normalized (so `12Z` stays `122` when
  /// normalizing, because Z may be a misread 2).
  static ({String body, String? flag}) _stripTaxFlag(
    String s, {
    required bool normalizeDigits,
  }) {
    final candidates = [
      _flagWithSpace.firstMatch(s),
      _flagAfterCents.firstMatch(s),
      if (!normalizeDigits) _flagAfterDigit.firstMatch(s),
    ];
    for (final match in candidates) {
      if (match == null) continue;
      final letter = match.group(2)!.toUpperCase();
      if (!taxFlagLetters.contains(letter)) continue;
      return (body: match.group(1)!.trim(), flag: letter);
    }
    return (body: s, flag: null);
  }

  static ({String body, bool changed}) _normalize(String s) {
    // Without at least one real digit there is nothing numeric to repair:
    // "SOO" must not become 500.
    if (!_asciiDigit.hasMatch(s)) return (body: s, changed: false);
    final buffer = StringBuffer();
    var changed = false;
    for (final char in s.split('')) {
      final digit = lookAlikeDigits[char];
      if (digit != null) {
        buffer.write(digit);
        changed = true;
      } else {
        buffer.write(char);
      }
    }
    var body = buffer.toString();
    if (_decimalComma.hasMatch(body)) {
      final last = body.lastIndexOf(',');
      body = '${body.substring(0, last)}.${body.substring(last + 1)}';
      changed = true;
    }
    return (body: body, changed: changed);
  }
}
