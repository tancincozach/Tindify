import '../../../core/errors/app_exception.dart';

/// Immutable purchase-confirmation input objects. Pure Dart: no UI, OCR,
/// Drift or plugin types. Receipt scanning is one way to produce a draft;
/// the confirm use case only knows about this validated purchase draft.
class PurchaseDraft {
  const PurchaseDraft({
    required this.scanSessionId,
    required this.supplierName,
    required this.lines,
    this.supplierId,
    this.receiptNumber,
    this.receiptDate,
    this.printedSubtotalCentavos,
    this.printedDiscountCentavos,
    this.printedTaxCentavos,
    this.printedTotalCentavos,
    this.exclusiveVatCentavos = 0,
    this.imagePath,
    this.notes,
  });

  /// Draft / scan session UUID; also the idempotency key for confirmation.
  final String scanSessionId;
  final String? supplierId;
  final String supplierName;

  /// Receipt or invoice number printed on the paper.
  final String? receiptNumber;

  /// Date without time, `YYYY-MM-DD`.
  final String? receiptDate;
  final int? printedSubtotalCentavos;
  final int? printedDiscountCentavos;
  final int? printedTaxCentavos;
  final int? printedTotalCentavos;

  /// VAT that arithmetic shows was added on top (spread with opposite sign).
  final int exclusiveVatCentavos;
  final String? imagePath;
  final String? notes;
  final List<PurchaseDraftLine> lines;
}

class PurchaseDraftLine {
  const PurchaseDraftLine({
    required this.description,
    this.productId,
    this.productUnitId,
    this.receiptQuantity,
    this.packSize,
    this.lineTotalCentavos,
    this.skipped = false,
    this.newProduct,
  });

  /// Description as printed on the receipt.
  final String description;
  final String? productId;
  final String? productUnitId;
  final int? receiptQuantity;
  final int? packSize;
  final int? lineTotalCentavos;

  /// Real receipt line that is not inventory (bag, delivery, personal item).
  final bool skipped;

  /// When present, the product is created inside the confirmation transaction.
  final NewProductInput? newProduct;
}

class NewProductInput {
  const NewProductInput({
    required this.key,
    required this.name,
    required this.units,
    required this.referenceCostCentavos,
    required this.referenceCostBaseQty,
    this.categoryId,
    this.sku,
    this.lowStockBaseQty,
    this.profitPercentBp,
  });

  /// Client key of the product to create. Lines that carry the same key
  /// share one new product (two receipt lines may be the same new item).
  final String key;
  final String name;
  final String? categoryId;
  final String? sku;
  final int referenceCostCentavos;
  final int referenceCostBaseQty;
  final int? lowStockBaseQty;
  final int? profitPercentBp;
  final List<NewProductUnitInput> units;
}

class NewProductUnitInput {
  const NewProductUnitInput({
    required this.unitId,
    required this.factor,
    required this.priceCentavos,
    this.barcode,
    this.isBase = false,
    this.isDefaultSale = false,
    this.allowsFraction = false,
  });

  final String unitId;
  final int factor;
  final int priceCentavos;
  final String? barcode;
  final bool isBase;
  final bool isDefaultSale;
  final bool allowsFraction;
}

/// Returns blocking reasons; an empty list means the purchase draft may be
/// confirmed. Warning-only checks belong to the parser/review layers.
List<String> validatePurchaseDraft(PurchaseDraft draft) {
  final issues = <String>[];
  var nonSkipped = 0;
  for (var i = 0; i < draft.lines.length; i++) {
    final line = draft.lines[i];
    if (line.skipped) continue;
    nonSkipped++;
    final label = 'Line ${i + 1}';
    final hasProduct =
        (line.productId != null && line.productId!.trim().isNotEmpty) ||
        line.newProduct != null;
    if (!hasProduct) {
      issues.add('$label: no confirmed product');
    }
    if (line.receiptQuantity == null || line.receiptQuantity! <= 0) {
      issues.add('$label: quantity must be greater than zero');
    }
    if (line.lineTotalCentavos == null || line.lineTotalCentavos! < 0) {
      issues.add('$label: line total is missing or negative');
    }
    if (line.packSize == null || line.packSize! < 1) {
      issues.add('$label: pack size must be at least 1');
    }
  }
  if (nonSkipped == 0) {
    issues.add('Purchase must contain at least one non-skipped line.');
  }
  for (final entry in {
    'printed subtotal': draft.printedSubtotalCentavos,
    'printed discount': draft.printedDiscountCentavos,
    'printed tax': draft.printedTaxCentavos,
    'printed total': draft.printedTotalCentavos,
  }.entries) {
    if (entry.value != null && entry.value! < 0) {
      issues.add('${entry.key} cannot be negative.');
    }
  }
  final discount = draft.printedDiscountCentavos ?? 0;
  if (discount > 0 && nonSkipped > 0) {
    var allocatable = 0;
    for (final line in draft.lines) {
      if (!line.skipped && (line.lineTotalCentavos ?? 0) > 0) {
        allocatable += line.lineTotalCentavos!;
      }
    }
    if (discount > allocatable) {
      issues.add('Receipt discount is larger than the item lines it reduces.');
    }
  }
  if (draft.exclusiveVatCentavos < 0) {
    issues.add('exclusive VAT cannot be negative.');
  }
  return issues;
}

/// Why one line could not be saved. The English message is for logs; the UI
/// shows a localized text built from [problem], [lineNumber] and
/// [productName].
enum PurchaseLineProblem {
  noProduct,
  productNotFound,
  productArchived,
  unitMismatch,
  noBaseUnit,
}

class PurchaseLineException extends ValidationException {
  const PurchaseLineException(
    super.message, {
    required this.problem,
    required this.lineNumber,
    this.productName,
  });

  final PurchaseLineProblem problem;

  /// 1-based.
  final int lineNumber;
  final String? productName;
}
