import '../../purchases/domain/purchase_draft.dart';
import 'parsed_receipt.dart';
import 'product_match.dart';
import 'receipt_draft_state.dart';
import 'review_reason.dart';

/// Rules for reviewing a receipt draft: line status, blocking issues,
/// warnings and the conversion to a purchase draft. Pure Dart.

/// Allowed difference between quantity × unit price and the line total, and
/// between summed lines and printed totals (spec: "by more than 1 centavo").
const int receiptToleranceCentavos = 1;

/// Status chip shown for each line.
enum LineStatus { matched, needsReview, unmatched, manuallyCorrected, skipped }

/// Every reason a line currently needs attention, recomputed from its values
/// so an owner's edit clears the reasons it resolves.
Set<ReviewReason> lineReasons(DraftLine line) {
  if (line.skipped) return const {};
  final reasons = <ReviewReason>{};
  // Line-level read reasons (e.g. low OCR confidence) stay until the owner
  // edits the line's values; choosing a product or skipping does not count.
  if (!line.userEdited) reasons.addAll(line.parseReasons);
  for (final field in [
    line.quantity,
    line.unitPriceCentavos,
    line.lineTotalCentavos,
  ]) {
    if (field.source != FieldSource.entered) reasons.addAll(field.reasons);
  }
  // Value-dependent reasons are recomputed below from the current values.
  reasons.removeAll(const {
    ReviewReason.missingQuantity,
    ReviewReason.missingUnitPrice,
    ReviewReason.missingLineTotal,
    ReviewReason.arithmeticMismatch,
    ReviewReason.zeroPrice,
  });
  final qty = line.quantity.value;
  final unit = line.unitPriceCentavos.value;
  final total = line.lineTotalCentavos.value;
  if (qty == null) reasons.add(ReviewReason.missingQuantity);
  if (unit == null) reasons.add(ReviewReason.missingUnitPrice);
  if (total == null) reasons.add(ReviewReason.missingLineTotal);
  if (qty != null &&
      unit != null &&
      total != null &&
      (qty * unit - total).abs() > receiptToleranceCentavos) {
    reasons.add(ReviewReason.arithmeticMismatch);
  }
  if (total == 0) reasons.add(ReviewReason.zeroPrice);
  if (!line.hasProduct) {
    reasons.add(ReviewReason.unmatched);
    if (line.matchReasons.contains(ReviewReason.aliasProductArchived)) {
      reasons.add(ReviewReason.aliasProductArchived);
    }
  } else if (!line.productConfirmed) {
    reasons.addAll(line.matchReasons);
  }
  return reasons;
}

LineStatus lineStatus(DraftLine line) {
  if (line.skipped) return LineStatus.skipped;
  if (!line.hasProduct) return LineStatus.unmatched;
  if (!line.productConfirmed || lineReasons(line).isNotEmpty) {
    return LineStatus.needsReview;
  }
  if (line.userEdited || line.userAdded || line.productChosenByOwner) {
    return LineStatus.manuallyCorrected;
  }
  return LineStatus.matched;
}

enum BlockingKind {
  noItemLines,
  noConfirmedProduct,
  invalidQuantity,
  missingLineTotal,
  invalidPackSize,
  discountTooLarge,
}

/// A problem that disables confirmation. [lineNumber] is 1-based.
class BlockingIssue {
  const BlockingIssue(this.kind, {this.lineNumber});
  final BlockingKind kind;
  final int? lineNumber;

  @override
  bool operator ==(Object other) =>
      other is BlockingIssue &&
      other.kind == kind &&
      other.lineNumber == lineNumber;

  @override
  int get hashCode => Object.hash(kind, lineNumber);

  @override
  String toString() => 'BlockingIssue($kind, $lineNumber)';
}

/// Blocking rules from spec section 4, "Totals and validation".
List<BlockingIssue> blockingIssues(ReceiptDraftState state) {
  final issues = <BlockingIssue>[];
  var itemLines = 0;
  var allocatable = 0;
  for (var i = 0; i < state.lines.length; i++) {
    final line = state.lines[i];
    if (line.skipped) continue;
    itemLines++;
    final n = i + 1;
    if (!line.hasProduct || !line.productConfirmed) {
      issues.add(BlockingIssue(BlockingKind.noConfirmedProduct, lineNumber: n));
    }
    final qty = line.quantity.value;
    if (qty == null || qty <= 0) {
      issues.add(BlockingIssue(BlockingKind.invalidQuantity, lineNumber: n));
    }
    final total = line.lineTotalCentavos.value;
    if (total == null || total < 0) {
      issues.add(BlockingIssue(BlockingKind.missingLineTotal, lineNumber: n));
    } else {
      allocatable += total;
    }
    if (line.packSize < 1) {
      issues.add(BlockingIssue(BlockingKind.invalidPackSize, lineNumber: n));
    }
  }
  if (itemLines == 0) {
    issues.add(const BlockingIssue(BlockingKind.noItemLines));
  }
  final discount = state.discountCentavos.value ?? 0;
  if (itemLines > 0 && discount > allocatable) {
    issues.add(const BlockingIssue(BlockingKind.discountTooLarge));
  }
  return issues;
}

enum WarningKind {
  arithmeticMismatch,
  zeroPrice,
  subtotalMismatch,
  totalMismatch,
  vatAddedOnTop,
  missingDate,
  futureDate,
  ambiguousDate,
  possibleDuplicate,
}

/// A warning shown on the confirmation screen; the owner may proceed.
class ReviewWarning {
  const ReviewWarning(
    this.kind, {
    this.lineNumber,
    this.expectedCentavos,
    this.actualCentavos,
    this.purchaseNumbers = const [],
  });
  final WarningKind kind;
  final int? lineNumber;

  /// For mismatches: the printed value and the value computed from lines.
  final int? expectedCentavos;
  final int? actualCentavos;

  /// For possible duplicates: the earlier purchases' numbers.
  final List<String> purchaseNumbers;

  @override
  String toString() => 'ReviewWarning($kind, line $lineNumber)';
}

/// Warning-only checks. [today] is `YYYY-MM-DD` in the store's time zone;
/// [duplicatePurchaseNumbers] come from the duplicate-receipt lookup.
List<ReviewWarning> reviewWarnings(
  ReceiptDraftState state, {
  required String today,
  List<String> duplicatePurchaseNumbers = const [],
}) {
  final warnings = <ReviewWarning>[];
  for (var i = 0; i < state.lines.length; i++) {
    final line = state.lines[i];
    if (line.skipped) continue;
    final reasons = lineReasons(line);
    if (reasons.contains(ReviewReason.arithmeticMismatch)) {
      warnings.add(
        ReviewWarning(
          WarningKind.arithmeticMismatch,
          lineNumber: i + 1,
          expectedCentavos: line.lineTotalCentavos.value,
          actualCentavos: line.quantity.value! * line.unitPriceCentavos.value!,
        ),
      );
    }
    if (reasons.contains(ReviewReason.zeroPrice)) {
      warnings.add(ReviewWarning(WarningKind.zeroPrice, lineNumber: i + 1));
    }
  }
  final totals = computeTotals(state);
  final subtotal = state.subtotalCentavos.value;
  // Some receipts print the subtotal after the discount; either is fine.
  final discount = state.discountCentavos.value ?? 0;
  bool near(int a, int b) => (a - b).abs() <= receiptToleranceCentavos;
  if (subtotal != null &&
      !near(totals.linesCentavos, subtotal) &&
      !near(totals.linesCentavos - discount, subtotal)) {
    warnings.add(
      ReviewWarning(
        WarningKind.subtotalMismatch,
        expectedCentavos: subtotal,
        actualCentavos: totals.linesCentavos,
      ),
    );
  }
  final printedTotal = state.totalCentavos.value;
  if (printedTotal != null &&
      (totals.purchaseCentavos - printedTotal).abs() >
          receiptToleranceCentavos) {
    warnings.add(
      ReviewWarning(
        WarningKind.totalMismatch,
        expectedCentavos: printedTotal,
        actualCentavos: totals.purchaseCentavos,
      ),
    );
  }
  if (state.vatAddedOnTop) {
    warnings.add(const ReviewWarning(WarningKind.vatAddedOnTop));
  }
  final date = state.receiptDate.value;
  if (date == null) {
    warnings.add(const ReviewWarning(WarningKind.missingDate));
  } else {
    if (date.compareTo(today) > 0) {
      warnings.add(const ReviewWarning(WarningKind.futureDate));
    }
    if (state.receiptDate.source != FieldSource.entered &&
        state.receiptDate.reasons.contains(ReviewReason.ambiguousDate)) {
      warnings.add(const ReviewWarning(WarningKind.ambiguousDate));
    }
  }
  if (duplicatePurchaseNumbers.isNotEmpty) {
    warnings.add(
      ReviewWarning(
        WarningKind.possibleDuplicate,
        purchaseNumbers: duplicatePurchaseNumbers,
      ),
    );
  }
  return warnings;
}

/// Money and stock figures for the review and confirmation screens.
class ReceiptTotals {
  const ReceiptTotals({
    required this.linesCentavos,
    required this.purchaseCentavos,
    required this.itemLineCount,
    required this.skippedLineCount,
    required this.stockUnits,
    required this.matchedProductCount,
    required this.newProductCount,
  });

  /// Sum of every line total, skipped lines included (it reconciles with the
  /// paper). Stored as the purchase's computed total.
  final int linesCentavos;

  /// What was paid: lines − discount + VAT added on top.
  final int purchaseCentavos;
  final int itemLineCount;
  final int skippedLineCount;

  /// Stock units added across item lines with a known quantity.
  final int stockUnits;

  /// Distinct existing products receiving stock.
  final int matchedProductCount;

  /// Distinct new products that will be created.
  final int newProductCount;
}

ReceiptTotals computeTotals(ReceiptDraftState state) {
  var lines = 0;
  var items = 0;
  var skipped = 0;
  var stock = 0;
  final existing = <String>{};
  final created = <String>{};
  for (final line in state.lines) {
    lines += line.lineTotalCentavos.value ?? 0;
    if (line.skipped) {
      skipped++;
      continue;
    }
    items++;
    stock += line.stockQuantity ?? 0;
    if (line.newProduct != null) {
      created.add(line.newProduct!.key);
    } else if (line.productId != null) {
      existing.add(line.productId!);
    }
  }
  final discount = state.discountCentavos.value ?? 0;
  return ReceiptTotals(
    linesCentavos: lines,
    purchaseCentavos: lines - discount + state.exclusiveVatCentavos,
    itemLineCount: items,
    skippedLineCount: skipped,
    stockUnits: stock,
    matchedProductCount: existing.length,
    newProductCount: created.length,
  );
}

/// The validated purchase input for the confirm use case.
PurchaseDraft toPurchaseDraft(
  ReceiptDraftState state, {
  required String scanSessionId,
  String? imagePath,
}) {
  String? text(ReceiptValue<String> value) {
    final trimmed = value.value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  return PurchaseDraft(
    scanSessionId: scanSessionId,
    supplierId: state.supplierId,
    supplierName: text(state.supplierName) ?? '',
    receiptNumber: text(state.receiptNumber),
    receiptDate: text(state.receiptDate),
    printedSubtotalCentavos: state.subtotalCentavos.value,
    printedDiscountCentavos: state.discountCentavos.value,
    printedTaxCentavos: state.taxCentavos.value,
    printedTotalCentavos: state.totalCentavos.value,
    exclusiveVatCentavos: state.exclusiveVatCentavos,
    imagePath: imagePath,
    notes: state.notes,
    lines: [
      for (final line in state.lines)
        PurchaseDraftLine(
          description: line.description.value ?? '',
          productId: line.skipped || !line.productConfirmed
              ? null
              : line.productId,
          receiptQuantity: line.quantity.value,
          packSize: line.packSize,
          lineTotalCentavos: line.lineTotalCentavos.value,
          skipped: line.skipped,
          newProduct: line.skipped ? null : line.newProduct,
        ),
    ],
  );
}

/// Builds the first draft state from the parser and matcher output.
/// [matches] is parallel to `parsed.lines`; [newLineId] makes stable line ids.
ReceiptDraftState buildInitialDraftState({
  required ParsedReceipt parsed,
  required List<ProductMatchResult> matches,
  required String Function() newLineId,
  Map<String, String> productNames = const {},
}) {
  final lines = <DraftLine>[];
  for (var i = 0; i < parsed.lines.length; i++) {
    final source = parsed.lines[i];
    final match = i < matches.length
        ? matches[i]
        : ProductMatchResult.unmatched;
    final productId = match.productId;
    final aliasPack = match.method == MatchMethod.alias ? match.packSize : null;
    final hasAliasPack = aliasPack != null && aliasPack >= 1;
    lines.add(
      DraftLine(
        id: newLineId(),
        description: ReceiptValue.read(source.description),
        quantity: source.quantity,
        unitPriceCentavos: source.unitPriceCentavos,
        lineTotalCentavos: source.lineTotalCentavos,
        packSize: hasAliasPack ? aliasPack : 1,
        packSizeFromAlias: hasAliasPack,
        code: source.code,
        parseReasons: source.reasons,
        productId: productId,
        productName: productId == null
            ? null
            : productNames[productId] ??
                  _candidateName(match.candidates, productId),
        matchMethod: match.method,
        candidates: match.candidates,
        matchReasons: match.reasons,
        productConfirmed: productId != null && match.method.isAutomatic,
      ),
    );
  }
  return ReceiptDraftState(
    supplierName: parsed.supplierName,
    receiptNumber: parsed.receiptNumber,
    receiptDate: parsed.receiptDate,
    subtotalCentavos: parsed.subtotalCentavos,
    discountCentavos: parsed.discountCentavos,
    taxCentavos: parsed.taxCentavos,
    totalCentavos: parsed.totalCentavos,
    vatAddedOnTop: parsed.exclusiveVatCentavos > 0,
    parseReasons: parsed.reasons,
    lines: lines,
  );
}

String? _candidateName(List<MatchCandidate> candidates, String productId) {
  for (final c in candidates) {
    if (c.productId == productId) return c.productName;
  }
  return null;
}
