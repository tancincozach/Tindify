import 'dart:math' as math;

import 'ocr_result.dart';
import 'parsed_receipt.dart';
import 'receipt_amount_parser.dart';
import 'receipt_date_parser.dart';
import 'receipt_parser_patterns.dart';
import 'receipt_row_builder.dart';
import 'review_reason.dart';

/// Turns an [OcrResult] into a [ParsedReceipt]. Pure Dart: no Flutter,
/// plugin or database imports.
///
/// Pipeline (spec Phase 3):
/// 1. Row reconstruction ([ReceiptRowBuilder]): elements, not OCR lines, are
///    de-skewed and grouped into printed rows.
/// 2. Zoning: header (supplier, receipt number, date), item rows, footer
///    (subtotal, discount, VAT breakdown, total). Payment rows are ignored.
/// 3. Token classification by position (the right-aligned amount column),
///    pattern and neighbours.
/// 4. Arithmetic resolution: `quantity × unit price = line total` (±1
///    centavo) decides which number is which.
/// 5. Provenance and review reasons on every field.
///
/// The parser never invents a value: a field is read, derived by exact
/// arithmetic from read fields, or missing.
class ReceiptParserService {
  const ReceiptParserService({this.rowBuilder = const ReceiptRowBuilder()});

  /// Row reconstruction stage; injectable to tune its overlap ratio.
  final ReceiptRowBuilder rowBuilder;

  /// Parses [ocr]. [today] is a calendar date (time is ignored) used to flag
  /// receipt dates in the future.
  ParsedReceipt parse(OcrResult ocr, {required DateTime today}) {
    final layout = rowBuilder.build(ocr);
    final rows = _RowAnalyzer(layout, today).analyze();
    final zones = _Zones.of(rows);

    final items = _ItemAssembler().assemble(
      rows.sublist(zones.itemStart, zones.footerStart),
    );
    final footer = _FooterReader.read(rows.sublist(zones.footerStart));
    final discount = _combineDiscounts([
      ...footer.discounts,
      ...items.summaryDiscounts,
    ], items.discounts);
    final date = _findDate(rows, today);

    return _Reconciler(
      lines: items.lines,
      footer: footer,
      discount: discount,
      date: date,
      supplierName: _findSupplier(rows.sublist(0, zones.itemStart)),
      receiptNumber: _findReceiptNumber(rows),
    ).build();
  }

  static ReceiptValue<String> _findSupplier(List<_Row> header) {
    for (var i = 0; i < header.length; i++) {
      if (!header[i].isSupplierCandidate) continue;
      var name = header[i].text;
      if (i + 1 < header.length &&
          kCompanySuffixRow.hasMatch(header[i + 1].upper)) {
        name = '$name ${header[i + 1].text}';
      }
      return ReceiptValue.read(name, rawText: name);
    }
    return const ReceiptValue.missing();
  }

  static ReceiptValue<String> _findReceiptNumber(List<_Row> rows) {
    for (final row in rows) {
      final number = row.receiptNumber;
      if (number != null) return ReceiptValue.read(number, rawText: row.text);
    }
    return const ReceiptValue.missing();
  }

  /// A row labelled "DATE" wins; otherwise the first date on the receipt.
  static ParsedReceiptDate? _findDate(List<_Row> rows, DateTime today) {
    for (final row in rows) {
      if (row.upper.contains('DATE') && row.date != null) return row.date;
    }
    for (final row in rows) {
      if (row.date != null) return row.date;
    }
    return null;
  }

  /// Item-level discount rows (a LESS/DISC/DISCOUNT keyword and an amount,
  /// no description of their own) found among the items are added to the
  /// receipt discount instead of becoming item lines: the spec spreads a
  /// receipt discount across lines by line total, and an item discount
  /// cannot be tied to its line reliably from OCR. When the footer prints a
  /// discount equal to the sum of the item discounts, it is a summary of
  /// them and is used alone; otherwise both are added. A sum of several
  /// rows is a derived value.
  static ReceiptValue<int> _combineDiscounts(
    List<ParsedAmount> footer,
    List<ParsedAmount> items,
  ) {
    int sum(List<ParsedAmount> list) =>
        list.fold(0, (total, a) => total + a.centavos.abs());

    final parts = footer.isNotEmpty && items.isNotEmpty
        ? (sum(footer) == sum(items) ? footer : [...footer, ...items])
        : [...footer, ...items];
    if (parts.isEmpty) return const ReceiptValue.missing();

    final normalized = parts.any((a) => a.normalizedDigits);
    final reasons = {if (normalized) ReviewReason.normalizedDigits};
    if (parts.length == 1) {
      return ReceiptValue.read(
        parts.single.centavos.abs(),
        rawText: parts.single.rawText,
        reasons: reasons,
      );
    }
    return ReceiptValue.derived(sum(parts), reasons: reasons);
  }
}

// ---------------------------------------------------------------------------
// Tokens and rows
// ---------------------------------------------------------------------------

/// A word on a row, after splitting glued tokens and merging separated
/// currency symbols and tax flags.
class _Tok {
  const _Tok(this.text, this.left, this.right, this.height, this.confidence);

  final String text;
  final double left;
  final double right;
  final double height;
  final double? confidence;

  bool get hasLetters => _letter.hasMatch(text);

  _Tok join(_Tok next, {String separator = ''}) => _Tok(
    '$text$separator${next.text}',
    left,
    next.right,
    math.max(height, next.height),
    _minNullable(confidence, next.confidence),
  );
}

enum _Kind {
  other,
  info,
  payment,
  discount,
  subtotal,
  vatExempt,
  zeroRated,
  vatable,
  vat,
  total;

  /// Kinds whose first appearance after the items starts the footer.
  bool get startsFooter => switch (this) {
    subtotal || vatExempt || zeroRated || vatable || vat || total => true,
    _ => false,
  };
}

/// One reconstructed row with everything later stages ask about it.
class _Row {
  _Row({
    required this.toks,
    required this.lastAmount,
    required this.lastInColumn,
    required this.today,
  }) : text = toks.map((t) => t.text).join(' '),
       upper = toks.map((t) => t.text).join(' ').toUpperCase();

  final List<_Tok> toks;
  final String text;
  final String upper;
  final DateTime today;

  /// Rightmost token read as money. Look-alike digits are repaired only when
  /// the token sits in the amount column (numeric by position).
  final ParsedAmount? lastAmount;

  /// The rightmost token is right-aligned with the amount column.
  final bool lastInColumn;

  late final _Kind kind = _classify();

  late final ParsedReceiptDate? date = ReceiptDateParser.find(
    text,
    today: today,
  );

  late final String? receiptNumber = _readReceiptNumber();

  late final _ItemTail tail = _TailResolver(this).resolve();

  double get height =>
      toks.isEmpty ? 0 : toks.map((t) => t.height).reduce(math.max);

  double? get minConfidence =>
      toks.map((t) => t.confidence).fold<double?>(null, _minNullable);

  /// Words with letters, not counting the rightmost amount.
  List<String> get labelWords => [
    for (final (i, tok) in toks.indexed)
      if (!(i == toks.length - 1 && lastAmount != null) && tok.hasLetters)
        tok.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9%]'), ''),
  ].where((w) => w.isNotEmpty).toList();

  /// Identity, contact and document lines that are never items or the
  /// supplier name.
  bool get isHeaderLine =>
      kHeaderLabelPattern.hasMatch(upper) ||
      kAddressPattern.hasMatch(upper) ||
      receiptNumber != null ||
      date != null;

  bool get isColumnHeader => kColumnHeaderWord.allMatches(upper).length >= 2;

  /// A discount row with no description of its own ("LESS: ITEM DISC").
  bool get isBareDiscount =>
      kind == _Kind.discount &&
      labelWords.every(
        (w) =>
            kDiscountPattern.hasMatch(w) ||
            kDiscountFillerWords.contains(w) ||
            !_letter.hasMatch(w),
      );

  bool get isSupplierCandidate {
    if (kind != _Kind.other || isHeaderLine || isColumnHeader) return false;
    final compact = text.replaceAll(RegExp(r'\s'), '');
    final letters = _letter.allMatches(compact).length;
    return letters >= 3 && letters * 2 >= compact.length;
  }

  /// Could start the item zone: an item with a line total, or a quantity
  /// row ("24 @ 12.50 300.00").
  bool get isItemCandidate {
    if (kind != _Kind.other || isHeaderLine) return false;
    final t = tail;
    if (t.hasValidMarker) return true;
    return t.total != null && t.hasDescription;
  }

  _Kind _classify() {
    if (kInfoRowPattern.hasMatch(upper)) return _Kind.info;
    final hasAmount = lastAmount != null;
    if (hasAmount && kDiscountPattern.hasMatch(upper)) return _Kind.discount;
    if (labelWords.length <= kPaymentRowMaxWords &&
        kPaymentPattern.hasMatch(upper)) {
      return _Kind.payment;
    }
    if (!hasAmount) return _Kind.other;
    if (kSubtotalPattern.hasMatch(upper)) return _Kind.subtotal;
    if (kVatExemptPattern.hasMatch(upper)) return _Kind.vatExempt;
    if (kZeroRatedPattern.hasMatch(upper)) return _Kind.zeroRated;
    if (kVatableSalesPattern.hasMatch(upper)) return _Kind.vatable;
    if (kVatAmountPattern.hasMatch(upper)) return _Kind.vat;
    if (kStrongTotalPattern.hasMatch(upper) || kTotalPattern.hasMatch(upper)) {
      return _Kind.total;
    }
    return _Kind.other;
  }

  String? _readReceiptNumber() {
    for (final match in kReceiptNumberPattern.allMatches(text)) {
      final value = match.group(1)!;
      if (_digit.hasMatch(value)) return value;
    }
    return null;
  }
}

/// Tokenizes rows and decides which rightmost tokens are in the amount
/// column.
class _RowAnalyzer {
  _RowAnalyzer(this.layout, this.today);

  final ReceiptLayout layout;
  final DateTime today;

  List<_Row> analyze() {
    final tokenRows = layout.rows.map(_tokenize).toList();
    final columnRight = _amountColumnRight(tokenRows);
    return [
      for (final toks in tokenRows)
        if (toks.isNotEmpty) _buildRow(toks, columnRight),
    ];
  }

  _Row _buildRow(List<_Tok> toks, double? columnRight) {
    final relRight = layout.relativeX(toks.last.right);
    final inColumn = columnRight == null
        ? relRight >= kAmountColumnFallbackMinRight
        : (relRight - columnRight).abs() <= kAmountColumnTolerance;
    return _Row(
      toks: toks,
      lastAmount: _money(toks.last.text, normalize: inColumn),
      lastInColumn: inColumn,
      today: today,
    );
  }

  /// Median right edge (content-relative) of rightmost tokens printed as
  /// decimal amounts, or null when the receipt has none.
  double? _amountColumnRight(List<List<_Tok>> rows) {
    final edges = [
      for (final toks in rows)
        if (toks.isNotEmpty && (_money(toks.last.text)?.hasDecimals ?? false))
          layout.relativeX(toks.last.right),
    ]..sort();
    if (edges.isEmpty) return null;
    return edges[edges.length ~/ 2];
  }

  List<_Tok> _tokenize(ReceiptRow row) =>
      _mergeAffixes([for (final token in row.tokens) ..._split(token)]);

  /// Splits an element on whitespace and splits "24@12.50" into three
  /// tokens. Sub-token positions are interpolated by character offset.
  Iterable<_Tok> _split(ReceiptToken token) sync* {
    final text = token.text;
    final charWidth = text.isEmpty
        ? 0.0
        : (token.right - token.left) / text.length;
    _Tok at(String part, int start) => _Tok(
      part,
      token.left + start * charWidth,
      token.left + (start + part.length) * charWidth,
      token.height,
      token.confidence,
    );

    for (final word in RegExp(r'\S+').allMatches(text)) {
      final glued = kGluedQuantityPrice.firstMatch(word.group(0)!);
      if (glued == null) {
        yield at(word.group(0)!, word.start);
        continue;
      }
      final qty = glued.group(1)!;
      final marker = glued.group(2)!;
      final price = glued.group(3)!;
      final priceStart = word.end - price.length;
      yield at(qty, word.start);
      yield at(marker, priceStart - marker.length);
      yield at(price, priceStart);
    }
  }

  /// Joins a currency symbol or minus printed as its own element to the
  /// amount after it, and a trailing tax-flag letter to the amount before it.
  static List<_Tok> _mergeAffixes(List<_Tok> toks) {
    final merged = <_Tok>[];
    for (var i = 0; i < toks.length; i++) {
      final tok = toks[i];
      final next = i + 1 < toks.length ? toks[i + 1] : null;
      if (next != null &&
          kStandaloneCurrency.hasMatch(tok.text) &&
          _money(next.text) != null) {
        merged.add(tok.join(next));
        i++;
      } else {
        merged.add(tok);
      }
    }
    if (merged.length >= 2) {
      final last = merged.last;
      final before = merged[merged.length - 2];
      final isFlag =
          last.text.length == 1 &&
          ReceiptAmountParser.taxFlagLetters.contains(last.text.toUpperCase());
      if (isFlag && _money(before.text) != null) {
        merged
          ..removeLast()
          ..removeLast()
          ..add(before.join(last, separator: ' '));
      }
    }
    return merged;
  }
}

/// Header / items / footer boundaries as row indexes.
class _Zones {
  const _Zones(this.itemStart, this.footerStart);

  /// Rows `[0, itemStart)` are the header.
  final int itemStart;

  /// Rows `[itemStart, footerStart)` are items; the rest is the footer.
  final int footerStart;

  factory _Zones.of(List<_Row> rows) {
    var itemStart = rows.indexWhere((r) => r.isItemCandidate);
    if (itemStart < 0) itemStart = rows.length;

    // A first item printed on two rows starts at its description row.
    if (itemStart > 0 && itemStart < rows.length) {
      final previous = rows[itemStart - 1];
      if (!rows[itemStart].tail.hasDescription &&
          previous.kind == _Kind.other &&
          !previous.isHeaderLine &&
          !previous.isColumnHeader &&
          previous.tail.isDescriptionOnly) {
        itemStart--;
      }
    }

    final searchFrom = itemStart == rows.length ? 0 : itemStart;
    var footerStart = rows.indexWhere((r) => r.kind.startsFooter, searchFrom);
    if (footerStart < 0) footerStart = rows.length;
    return _Zones(math.min(itemStart, footerStart), footerStart);
  }
}

// ---------------------------------------------------------------------------
// Item rows
// ---------------------------------------------------------------------------

/// A numeric token at the end of an item row.
class _Num {
  const _Num(this.tok, {this.amount, this.quantity, this.isMarker = false});

  final _Tok tok;

  /// Read as money (null for glued quantities such as "24PCS").
  final ParsedAmount? amount;

  /// Usable as a quantity: a positive whole number up to [kMaxQuantity].
  final int? quantity;
  final bool isMarker;
}

/// What an item row says once its numbers are resolved.
class _ItemTail {
  const _ItemTail({
    required this.description,
    this.code,
    this.quantity,
    this.unitPrice,
    this.total,
    this.hasValidMarker = false,
  });

  final String description;
  final String? code;
  final _Num? quantity;
  final _Num? unitPrice;
  final _Num? total;

  /// Quantity and unit price came from an "@"/"x" pattern.
  final bool hasValidMarker;

  bool get hasDescription => _letter.hasMatch(description);
  bool get hasNumbers => quantity != null || unitPrice != null || total != null;
  bool get isDescriptionOnly => hasDescription && !hasNumbers;
}

/// Splits an item row into description and trailing numbers and decides,
/// using position and arithmetic, which number is which.
class _TailResolver {
  _TailResolver(this.row);

  final _Row row;

  _ItemTail resolve() {
    final (numbers, firstNumberAt) = _trailingNumbers();
    var description = row.toks.sublist(0, firstNumberAt);
    var tail = numbers;

    final markerAt = tail.lastIndexWhere((n) => n.isMarker);
    if (markerAt >= 0) {
      final marked = _resolveMarker(description, tail, markerAt);
      if (marked != null) return marked;
      // "28G X 10": not a quantity pattern; the marker is description text.
      description = [...description, ..._toks(tail.sublist(0, markerAt + 1))];
      tail = tail.sublist(markerAt + 1);
    }

    final total = tail.isEmpty ? null : tail.last;
    if (total == null || total.amount == null || !row.lastInColumn) {
      return _build([...description, ..._toks(tail)]);
    }

    var rest = tail.sublist(0, tail.length - 1);
    while (rest.length > 2) {
      description = [...description, rest.first.tok];
      rest = rest.sublist(1);
    }
    if (rest.length == 2) {
      final pair = _resolvePair(rest[0], rest[1], total);
      if (pair != null) {
        return _build(
          description,
          quantity: pair.quantity,
          unitPrice: pair.unitPrice,
          total: total,
        );
      }
      description = [...description, rest.first.tok];
      rest = rest.sublist(1);
    }
    if (rest.length == 1) {
      final single = rest.single;
      if (_isQuantityColumn(single, description, total)) {
        return _build(description, quantity: single, total: total);
      }
      if (_isUnitPriceColumn(single, description)) {
        return _build(description, unitPrice: single, total: total);
      }
      description = [...description, single.tok];
    }
    return _build(description, total: total);
  }

  /// Numbers at the end of the row, left to right, and the index of the
  /// first token they use. Walks leftwards from the last token while tokens
  /// are amounts, quantities, markers or a unit word following a quantity.
  (List<_Num>, int) _trailingNumbers() {
    final toks = row.toks;
    final found = <_Num>[];
    var i = toks.length - 1;
    while (i >= 0) {
      final tok = toks[i];
      if (kQuantityMarkers.contains(tok.text)) {
        found.add(_Num(tok, isMarker: true));
        i--;
        continue;
      }
      final glued = kGluedQuantity.firstMatch(tok.text);
      if (glued != null) {
        final value = int.parse(
          glued.group(1) ?? glued.group(2) ?? glued.group(3)!,
        );
        found.add(_Num(tok, quantity: _validQuantity(value)));
        i--;
        continue;
      }
      if (i > 0 && kQuantityUnitWord.hasMatch(tok.text)) {
        final count = _money(toks[i - 1].text)?.plainIntegerValue;
        if (count != null) {
          found.add(
            _Num(
              toks[i - 1].join(tok, separator: ' '),
              quantity: _validQuantity(count),
            ),
          );
          i -= 2;
          continue;
        }
      }
      final amount = i == toks.length - 1 ? row.lastAmount : _money(tok.text);
      if (amount == null) break;
      found.add(
        _Num(
          tok,
          amount: amount,
          quantity: _validQuantity(amount.plainIntegerValue),
        ),
      );
      i--;
    }
    return (found.reversed.toList(), i + 1);
  }

  /// "24 @ 12.50 [300.00]". Null when the marker is not between a quantity
  /// and an amount.
  _ItemTail? _resolveMarker(
    List<_Tok> description,
    List<_Num> tail,
    int markerAt,
  ) {
    final valid =
        markerAt > 0 &&
        tail[markerAt - 1].quantity != null &&
        markerAt + 1 < tail.length &&
        tail[markerAt + 1].amount != null;
    if (!valid) return null;
    final afterUnit = markerAt + 2 < tail.length ? tail.last : null;
    return _build(
      [...description, ..._toks(tail.sublist(0, markerAt - 1))],
      quantity: tail[markerAt - 1],
      unitPrice: tail[markerAt + 1],
      total: afterUnit?.amount == null ? null : afterUnit,
      hasValidMarker: true,
    );
  }

  /// Two numbers before the total: whichever order multiplies to the total
  /// (±1 centavo) wins. Otherwise position decides (quantity, unit price),
  /// provided the left one can be a quantity; the line will then carry
  /// `arithmeticMismatch`.
  ({_Num quantity, _Num unitPrice})? _resolvePair(_Num a, _Num b, _Num total) {
    bool fits(_Num qty, _Num unit) =>
        qty.quantity != null &&
        unit.amount != null &&
        (qty.quantity! * unit.amount!.centavos - total.amount!.centavos)
                .abs() <=
            1;
    if (fits(a, b)) return (quantity: a, unitPrice: b);
    if (fits(b, a)) return (quantity: b, unitPrice: a);
    if (a.quantity != null && b.amount != null && !b.amount!.isPlainInteger) {
      return (quantity: a, unitPrice: b);
    }
    return null;
  }

  /// A lone whole number is a quantity only when it stands apart from the
  /// description (a column, not "LUCKY ME 55") and the total can be that
  /// many equal centavo prices (±1 centavo). Numbers glued to letters
  /// ("1KG", "72s", "3in1") never reach this point.
  bool _isQuantityColumn(_Num single, List<_Tok> description, _Num total) {
    final qty = single.quantity;
    if (qty == null || !_standsApart(single, description)) return false;
    final remainder = total.amount!.centavos.abs() % qty;
    return remainder <= 1 || qty - remainder <= 1;
  }

  /// A lone price-shaped amount (two decimals or a currency sign) set apart
  /// from the description is a unit price; the quantity stays missing.
  bool _isUnitPriceColumn(_Num single, List<_Tok> description) {
    final amount = single.amount;
    if (amount == null || single.quantity != null) return false;
    final priceShaped =
        amount.hasCurrency || RegExp(r'\.\d{2}\b').hasMatch(amount.rawText);
    return priceShaped && _standsApart(single, description);
  }

  bool _standsApart(_Num number, List<_Tok> description) {
    if (description.isEmpty) return true;
    final gap = number.tok.left - description.last.right;
    return gap >= kQuantityColumnMinGap * row.height;
  }

  _ItemTail _build(
    List<_Tok> description, {
    _Num? quantity,
    _Num? unitPrice,
    _Num? total,
    bool hasValidMarker = false,
  }) {
    var words = description;
    String? code;
    if (words.length > 1 && kItemCodePattern.hasMatch(words.first.text)) {
      code = words.first.text;
      words = words.sublist(1);
    }
    return _ItemTail(
      description: words.map((t) => t.text).join(' ').trim(),
      code: code,
      quantity: quantity,
      unitPrice: unitPrice,
      total: total,
      hasValidMarker: hasValidMarker,
    );
  }

  static int? _validQuantity(int? value) =>
      value != null && value >= 1 && value <= kMaxQuantity ? value : null;

  static List<_Tok> _toks(List<_Num> numbers) => [
    for (final n in numbers) n.tok,
  ];
}

/// An item line being assembled from one or two rows.
class _LineDraft {
  _LineDraft(this.tail, this.confidence)
    : description = tail.description,
      quantity = tail.quantity,
      unitPrice = tail.unitPrice,
      total = tail.total;

  final _ItemTail tail;
  String description;
  _Num? quantity;
  _Num? unitPrice;
  _Num? total;
  double? confidence;

  bool get hasOnlyTotal =>
      total != null && quantity == null && unitPrice == null;
}

class _AssembledItems {
  const _AssembledItems(this.lines, this.discounts, this.summaryDiscounts);
  final List<ParsedReceiptLine> lines;

  /// Item-level discount rows.
  final List<ParsedAmount> discounts;

  /// "TOTAL DISCOUNT" rows printed before the footer starts; they summarize
  /// the receipt's discounts, so they count as footer discounts.
  final List<ParsedAmount> summaryDiscounts;
}

/// Walks the item zone top to bottom, joining two-row items.
class _ItemAssembler {
  final List<_LineDraft> _drafts = [];
  final List<ParsedAmount> _discounts = [];
  final List<ParsedAmount> _summaryDiscounts = [];
  final List<_Row> _pendingDescriptions = [];

  /// Description rows kept while waiting for a numbers-only row. Two allows
  /// one wrapped description line.
  static const int _maxPendingDescriptionRows = 2;

  _AssembledItems assemble(List<_Row> rows) {
    for (final row in rows) {
      _accept(row);
    }
    return _AssembledItems(
      _drafts.map(_finish).toList(),
      _discounts,
      _summaryDiscounts,
    );
  }

  void _accept(_Row row) {
    if (row.kind == _Kind.info || row.kind == _Kind.payment) {
      _pendingDescriptions.clear();
      return;
    }
    if (row.isBareDiscount) {
      final summary = kTotalPattern.hasMatch(row.upper);
      (summary ? _summaryDiscounts : _discounts).add(row.lastAmount!);
      _pendingDescriptions.clear();
      return;
    }
    final tail = row.tail;
    if (tail.isDescriptionOnly) {
      _pendingDescriptions.add(row);
      if (_pendingDescriptions.length > _maxPendingDescriptionRows) {
        _pendingDescriptions.removeAt(0);
      }
      return;
    }
    if (!tail.hasNumbers) return; // separators, blank or symbol-only rows

    if (!tail.hasDescription) {
      _acceptNumbersOnly(row, tail);
    } else {
      _drafts.add(_LineDraft(tail, row.minConfidence));
    }
    _pendingDescriptions.clear();
  }

  /// A row of numbers with no description: the second row of a two-row
  /// item, or quantity details for the line above.
  void _acceptNumbersOnly(_Row row, _ItemTail tail) {
    if (_pendingDescriptions.isNotEmpty) {
      final draft = _LineDraft(tail, row.minConfidence)
        ..description = _pendingDescriptions.map((r) => r.text).join(' ');
      for (final pending in _pendingDescriptions) {
        draft.confidence = _minNullable(
          draft.confidence,
          pending.minConfidence,
        );
      }
      _drafts.add(draft);
      return;
    }
    final previous = _drafts.isEmpty ? null : _drafts.last;
    if (previous != null && previous.hasOnlyTotal && tail.total == null) {
      previous
        ..quantity = tail.quantity
        ..unitPrice = tail.unitPrice
        ..confidence = _minNullable(previous.confidence, row.minConfidence);
      return;
    }
    // No description to attach to: keep the numbers, never invent a name.
    _drafts.add(_LineDraft(tail, row.minConfidence));
  }

  ParsedReceiptLine _finish(_LineDraft draft) {
    final qty = draft.quantity?.quantity;
    final unit = draft.unitPrice?.amount;
    final total = draft.total?.amount;

    final quantity = qty == null
        ? const ReceiptValue<int>.missing(
            reasons: {ReviewReason.missingQuantity},
          )
        : ReceiptValue<int>.read(qty, rawText: draft.quantity!.tok.text);

    var unitPrice = unit == null
        ? const ReceiptValue<int>.missing(
            reasons: {ReviewReason.missingUnitPrice},
          )
        : _readMoney(unit);
    var lineTotal = total == null
        ? const ReceiptValue<int>.missing(
            reasons: {ReviewReason.missingLineTotal},
          )
        : _readMoney(total);

    // Derivations: exact arithmetic from read values only.
    if (total == null && qty != null && unit != null) {
      lineTotal = ReceiptValue.derived(qty * unit.centavos);
    }
    if (unit == null && qty != null && total != null) {
      if (total.centavos % qty == 0) {
        unitPrice = ReceiptValue.derived(total.centavos ~/ qty);
      }
    }

    final reasons = <ReviewReason>{
      if (qty != null &&
          unit != null &&
          total != null &&
          (qty * unit.centavos - total.centavos).abs() > 1)
        ReviewReason.arithmeticMismatch,
      if (lineTotal.value == 0) ReviewReason.zeroPrice,
      if (draft.confidence != null && draft.confidence! < kLowOcrConfidence)
        ReviewReason.lowOcrConfidence,
    };

    return ParsedReceiptLine(
      description: draft.description.replaceAll(RegExp(r'\s+'), ' ').trim(),
      code: draft.tail.code,
      quantity: quantity,
      unitPriceCentavos: unitPrice,
      lineTotalCentavos: lineTotal,
      reasons: reasons,
      ocrConfidence: draft.confidence,
    );
  }
}

// ---------------------------------------------------------------------------
// Footer and receipt-level reconciliation
// ---------------------------------------------------------------------------

class _Footer {
  ParsedAmount? subtotal;
  ParsedAmount? total;
  ParsedAmount? tax;
  ParsedAmount? vatable;
  ParsedAmount? vatExempt;
  ParsedAmount? zeroRated;
  final List<ParsedAmount> discounts = [];
}

abstract final class _FooterReader {
  static _Footer read(List<_Row> rows) {
    final footer = _Footer();
    var totalStrength = 0;
    ParsedAmount? weakTotal;
    for (final row in rows) {
      final amount = row.lastAmount;
      if (amount == null) continue;
      switch (row.kind) {
        case _Kind.subtotal:
          footer.subtotal ??= amount;
        case _Kind.discount:
          footer.discounts.add(amount);
        case _Kind.vat:
          footer.tax ??= amount;
        case _Kind.vatable:
          footer.vatable ??= amount;
        case _Kind.vatExempt:
          footer.vatExempt ??= amount;
        case _Kind.zeroRated:
          footer.zeroRated ??= amount;
        case _Kind.total:
          final strength = kStrongTotalPattern.hasMatch(row.upper) ? 2 : 1;
          if (strength == 1) weakTotal ??= amount;
          if (strength >= totalStrength) {
            footer.total = amount;
            totalStrength = strength;
          }
        case _Kind.other || _Kind.info || _Kind.payment:
          break;
      }
    }
    // "TOTAL 1,000.00 / LESS 50.00 / AMOUNT DUE 950.00": the plain TOTAL is
    // the subtotal when no SUBTOTAL row was printed.
    if (footer.subtotal == null &&
        totalStrength == 2 &&
        weakTotal != null &&
        weakTotal.centavos != footer.total!.centavos) {
      footer.subtotal = weakTotal;
    }
    return footer;
  }
}

/// Receipt-level fields, VAT handling and totals check.
class _Reconciler {
  _Reconciler({
    required this.lines,
    required this.footer,
    required this.discount,
    required this.date,
    required this.supplierName,
    required this.receiptNumber,
  });

  final List<ParsedReceiptLine> lines;
  final _Footer footer;
  final ReceiptValue<int> discount;
  final ParsedReceiptDate? date;
  final ReceiptValue<String> supplierName;
  final ReceiptValue<String> receiptNumber;

  ParsedReceipt build() {
    final reasons = <ReviewReason>{};
    final receiptDate = _receiptDate(reasons);
    final exclusiveVat = _checkTotals(reasons);
    return ParsedReceipt(
      supplierName: supplierName,
      receiptNumber: receiptNumber,
      receiptDate: receiptDate,
      subtotalCentavos: _optionalMoney(footer.subtotal),
      discountCentavos: discount,
      taxCentavos: _optionalMoney(footer.tax),
      totalCentavos: _optionalMoney(footer.total),
      vatableSalesCentavos: _optionalMoney(footer.vatable),
      vatExemptSalesCentavos: _optionalMoney(footer.vatExempt),
      zeroRatedSalesCentavos: _optionalMoney(footer.zeroRated),
      exclusiveVatCentavos: exclusiveVat,
      lines: lines,
      reasons: reasons,
    );
  }

  ReceiptValue<String> _receiptDate(Set<ReviewReason> receiptReasons) {
    final found = date;
    if (found == null) {
      receiptReasons.add(ReviewReason.missingDate);
      return const ReceiptValue.missing(reasons: {ReviewReason.missingDate});
    }
    final reasons = {
      if (found.ambiguous) ReviewReason.ambiguousDate,
      if (found.future) ReviewReason.futureDate,
    };
    receiptReasons.addAll(reasons);
    return ReceiptValue.read(
      found.isoDate,
      rawText: found.rawText,
      reasons: reasons,
    );
  }

  /// Prices are VAT-inclusive by default: lines − discount ≈ total. When
  /// only lines − discount + VAT matches, the VAT was added on top and is
  /// returned as exclusive VAT. Tolerance is 1 centavo per line.
  int _checkTotals(Set<ReviewReason> reasons) {
    final subtotal = footer.subtotal?.centavos;
    final total = footer.total?.centavos;
    if (subtotal == null && total == null) return 0;

    final sum = lines.fold(0, (s, l) => s + (l.lineTotalCentavos.value ?? 0));
    final net = sum - (discount.value ?? 0);
    final tolerance = math.max(1, lines.length);
    bool near(int a, int b) => (a - b).abs() <= tolerance;

    final tax = footer.tax?.centavos ?? 0;
    final inclusive = total != null && near(net, total);
    final addedOnTop =
        total != null && !inclusive && tax > 0 && near(net + tax, total);
    final subtotalAgrees =
        subtotal != null && (near(sum, subtotal) || near(net, subtotal));

    if (addedOnTop) reasons.add(ReviewReason.vatAddedOnTop);
    if (!subtotalAgrees && !inclusive && !addedOnTop) {
      reasons.add(ReviewReason.totalMismatch);
    }
    return addedOnTop ? tax : 0;
  }

  static ReceiptValue<int> _optionalMoney(ParsedAmount? amount) =>
      amount == null ? const ReceiptValue.missing() : _readMoney(amount);
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

final RegExp _letter = RegExp('[A-Za-z]');
final RegExp _digit = RegExp(r'\d');

/// Money from a token, rejecting implausible amounts (barcodes, TINs).
/// Strict parsing is tried first so a tax flag such as `850Z` is not read as
/// a misprinted digit.
ParsedAmount? _money(String text, {bool normalize = false}) {
  final amount =
      ReceiptAmountParser.parse(text) ??
      (normalize
          ? ReceiptAmountParser.parse(text, normalizeDigits: true)
          : null);
  if (amount == null || amount.centavos.abs() > kMaxPlausibleAmountCentavos) {
    return null;
  }
  return amount;
}

ReceiptValue<int> _readMoney(ParsedAmount amount) => ReceiptValue.read(
  amount.centavos,
  rawText: amount.rawText,
  reasons: {if (amount.normalizedDigits) ReviewReason.normalizedDigits},
);

double? _minNullable(double? a, double? b) {
  if (a == null) return b;
  if (b == null) return a;
  return math.min(a, b);
}
