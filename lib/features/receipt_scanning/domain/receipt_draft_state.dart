import 'dart:convert';

import '../../purchases/domain/purchase_draft.dart';
import 'parsed_receipt.dart';
import 'product_match.dart';
import 'review_reason.dart';

/// Version of the persisted draft-state JSON. Bump it and add a migration in
/// [ReceiptDraftState.fromJson] when the shape changes.
const int receiptDraftStateVersion = 1;

/// The parsed and owner-edited state of one scan session, persisted as
/// versioned JSON in `receipt_drafts.draft_state_json` after every edit.
///
/// Pure data: immutable, no Flutter or database types.
class ReceiptDraftState {
  const ReceiptDraftState({
    this.supplierName = const ReceiptValue.missing(),
    this.supplierId,
    this.receiptNumber = const ReceiptValue.missing(),
    this.receiptDate = const ReceiptValue.missing(),
    this.subtotalCentavos = const ReceiptValue.missing(),
    this.discountCentavos = const ReceiptValue.missing(),
    this.taxCentavos = const ReceiptValue.missing(),
    this.totalCentavos = const ReceiptValue.missing(),
    this.vatAddedOnTop = false,
    this.parseReasons = const {},
    this.lines = const [],
    this.notes,
  });

  final ReceiptValue<String> supplierName;

  /// Supplier picked from the suppliers table, if any. The name is always
  /// stored as text on the purchase as well.
  final String? supplierId;
  final ReceiptValue<String> receiptNumber;

  /// `YYYY-MM-DD`, no time.
  final ReceiptValue<String> receiptDate;
  final ReceiptValue<int> subtotalCentavos;
  final ReceiptValue<int> discountCentavos;
  final ReceiptValue<int> taxCentavos;
  final ReceiptValue<int> totalCentavos;

  /// True when the printed VAT was added on top of line prices; it is then
  /// spread across lines like a discount with the opposite sign.
  final bool vatAddedOnTop;

  /// Receipt-level reasons reported by the parser.
  final Set<ReviewReason> parseReasons;
  final List<DraftLine> lines;
  final String? notes;

  /// VAT spread across lines; zero for VAT-inclusive receipts.
  int get exclusiveVatCentavos => vatAddedOnTop ? (taxCentavos.value ?? 0) : 0;

  DraftLine? lineById(String id) {
    for (final line in lines) {
      if (line.id == id) return line;
    }
    return null;
  }

  ReceiptDraftState copyWith({
    ReceiptValue<String>? supplierName,
    String? Function()? supplierId,
    ReceiptValue<String>? receiptNumber,
    ReceiptValue<String>? receiptDate,
    ReceiptValue<int>? subtotalCentavos,
    ReceiptValue<int>? discountCentavos,
    ReceiptValue<int>? taxCentavos,
    ReceiptValue<int>? totalCentavos,
    bool? vatAddedOnTop,
    List<DraftLine>? lines,
    String? Function()? notes,
  }) {
    return ReceiptDraftState(
      supplierName: supplierName ?? this.supplierName,
      supplierId: supplierId == null ? this.supplierId : supplierId(),
      receiptNumber: receiptNumber ?? this.receiptNumber,
      receiptDate: receiptDate ?? this.receiptDate,
      subtotalCentavos: subtotalCentavos ?? this.subtotalCentavos,
      discountCentavos: discountCentavos ?? this.discountCentavos,
      taxCentavos: taxCentavos ?? this.taxCentavos,
      totalCentavos: totalCentavos ?? this.totalCentavos,
      vatAddedOnTop: vatAddedOnTop ?? this.vatAddedOnTop,
      parseReasons: parseReasons,
      lines: lines ?? this.lines,
      notes: notes == null ? this.notes : notes(),
    );
  }

  /// Replaces the line with the same id.
  ReceiptDraftState replaceLine(DraftLine line) =>
      copyWith(lines: [for (final l in lines) l.id == line.id ? line : l]);

  /// Drops an OCR-mistake line (removed lines are not saved anywhere).
  ReceiptDraftState removeLine(String id) => copyWith(
    lines: [
      for (final l in lines)
        if (l.id != id) l,
    ],
  );

  ReceiptDraftState addLine(DraftLine line) =>
      copyWith(lines: [...lines, line]);

  Map<String, Object?> toJson() => {
    'version': receiptDraftStateVersion,
    'supplier_name': supplierName.toJson(),
    'supplier_id': supplierId,
    'receipt_number': receiptNumber.toJson(),
    'receipt_date': receiptDate.toJson(),
    'subtotal': subtotalCentavos.toJson(),
    'discount': discountCentavos.toJson(),
    'tax': taxCentavos.toJson(),
    'total': totalCentavos.toJson(),
    'vat_added_on_top': vatAddedOnTop,
    'parse_reasons': reviewReasonsToJson(parseReasons),
    'lines': [for (final line in lines) line.toJson()],
    'notes': notes,
  };

  String toJsonString() => jsonEncode(toJson());

  /// Throws [FormatException] for JSON written by a newer app version.
  factory ReceiptDraftState.fromJson(Map<String, Object?> json) {
    final version = (json['version'] as num?)?.toInt() ?? 0;
    if (version > receiptDraftStateVersion) {
      throw FormatException('Unsupported receipt draft version $version.');
    }
    return ReceiptDraftState(
      supplierName: ReceiptValue.fromJson<String>(json['supplier_name']),
      supplierId: json['supplier_id'] as String?,
      receiptNumber: ReceiptValue.fromJson<String>(json['receipt_number']),
      receiptDate: ReceiptValue.fromJson<String>(json['receipt_date']),
      subtotalCentavos: ReceiptValue.fromJson<int>(json['subtotal']),
      discountCentavos: ReceiptValue.fromJson<int>(json['discount']),
      taxCentavos: ReceiptValue.fromJson<int>(json['tax']),
      totalCentavos: ReceiptValue.fromJson<int>(json['total']),
      vatAddedOnTop: json['vat_added_on_top'] as bool? ?? false,
      parseReasons: reviewReasonsFromJson(json['parse_reasons']),
      lines: [
        for (final line in (json['lines'] as List? ?? const []))
          if (line is Map) DraftLine.fromJson(Map<String, Object?>.from(line)),
      ],
      notes: json['notes'] as String?,
    );
  }

  factory ReceiptDraftState.fromJsonString(String source) =>
      ReceiptDraftState.fromJson(
        Map<String, Object?>.from(jsonDecode(source) as Map),
      );
}

/// One receipt line as the owner is reviewing it.
class DraftLine {
  const DraftLine({
    required this.id,
    required this.description,
    this.quantity = const ReceiptValue.missing(),
    this.unitPriceCentavos = const ReceiptValue.missing(),
    this.lineTotalCentavos = const ReceiptValue.missing(),
    this.packSize = 1,
    this.packSizeFromAlias = false,
    this.code,
    this.parseReasons = const {},
    this.productId,
    this.productName,
    this.matchMethod = MatchMethod.none,
    this.candidates = const [],
    this.matchReasons = const {},
    this.productConfirmed = false,
    this.newProduct,
    this.skipped = false,
    this.userAdded = false,
    this.userEdited = false,
  });

  /// Stable client id; also keys a new product requested by this line.
  final String id;
  final ReceiptValue<String> description;
  final ReceiptValue<int> quantity;
  final ReceiptValue<int> unitPriceCentavos;
  final ReceiptValue<int> lineTotalCentavos;

  /// Stock units per purchased unit (at least 1).
  final int packSize;

  /// The pack size was prefilled from a learned alias.
  final bool packSizeFromAlias;
  final String? code;

  /// Line-level reasons from the parser (low OCR confidence...). Reasons that
  /// depend on values (arithmetic, missing, zero price) are recomputed live.
  final Set<ReviewReason> parseReasons;

  /// Existing product assigned or suggested for this line.
  final String? productId;

  /// Display name of [productId], or of [newProduct].
  final String? productName;
  final MatchMethod matchMethod;
  final List<MatchCandidate> candidates;
  final Set<ReviewReason> matchReasons;

  /// True for automatic matches and products the owner picked or confirmed.
  final bool productConfirmed;

  /// A product to create inside the confirmation transaction.
  final NewProductInput? newProduct;

  /// A real receipt line that is not inventory: saved, no stock movement.
  final bool skipped;

  /// Added by the owner because OCR missed it.
  final bool userAdded;

  /// The owner changed something on this line.
  final bool userEdited;

  bool get hasProduct =>
      (productId != null && productId!.isNotEmpty) || newProduct != null;

  /// receipt quantity × pack size, when the quantity is known.
  int? get stockQuantity {
    final qty = quantity.value;
    return qty == null ? null : qty * packSize;
  }

  DraftLine copyWith({
    ReceiptValue<String>? description,
    ReceiptValue<int>? quantity,
    ReceiptValue<int>? unitPriceCentavos,
    ReceiptValue<int>? lineTotalCentavos,
    int? packSize,
    bool? packSizeFromAlias,
    String? Function()? productId,
    String? Function()? productName,
    MatchMethod? matchMethod,
    List<MatchCandidate>? candidates,
    Set<ReviewReason>? matchReasons,
    bool? productConfirmed,
    NewProductInput? Function()? newProduct,
    bool? skipped,
    bool? userEdited,
  }) {
    return DraftLine(
      id: id,
      description: description ?? this.description,
      quantity: quantity ?? this.quantity,
      unitPriceCentavos: unitPriceCentavos ?? this.unitPriceCentavos,
      lineTotalCentavos: lineTotalCentavos ?? this.lineTotalCentavos,
      packSize: packSize ?? this.packSize,
      packSizeFromAlias: packSizeFromAlias ?? this.packSizeFromAlias,
      code: code,
      parseReasons: parseReasons,
      productId: productId == null ? this.productId : productId(),
      productName: productName == null ? this.productName : productName(),
      matchMethod: matchMethod ?? this.matchMethod,
      candidates: candidates ?? this.candidates,
      matchReasons: matchReasons ?? this.matchReasons,
      productConfirmed: productConfirmed ?? this.productConfirmed,
      newProduct: newProduct == null ? this.newProduct : newProduct(),
      skipped: skipped ?? this.skipped,
      userAdded: userAdded,
      userEdited: userEdited ?? this.userEdited,
    );
  }

  /// Assigns an existing product chosen or confirmed by the owner. Choosing
  /// a product is not an edit of the printed values, so their read-time
  /// reasons stay until the values themselves are edited. Picking a product
  /// other than the automatic match records the line as matched by hand.
  DraftLine withChosenProduct({
    required String productId,
    required String productName,
  }) => copyWith(
    productId: () => productId,
    productName: () => productName,
    productConfirmed: true,
    newProduct: () => null,
    matchMethod: productId == this.productId ? null : MatchMethod.none,
  );

  /// True when the owner, not the matcher, decided this line's product.
  bool get productChosenByOwner =>
      productConfirmed && (newProduct != null || !matchMethod.isAutomatic);

  /// Requests a new product, created when the purchase is confirmed.
  DraftLine withNewProduct(NewProductInput input) => copyWith(
    productId: () => null,
    productName: () => input.name,
    productConfirmed: true,
    newProduct: () => input,
    matchMethod: MatchMethod.none,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'description': description.toJson(),
    'quantity': quantity.toJson(),
    'unit_price': unitPriceCentavos.toJson(),
    'line_total': lineTotalCentavos.toJson(),
    'pack_size': packSize,
    'pack_size_from_alias': packSizeFromAlias,
    'code': code,
    'parse_reasons': reviewReasonsToJson(parseReasons),
    'product_id': productId,
    'product_name': productName,
    'match_method': matchMethod.name,
    'candidates': [for (final c in candidates) c.toJson()],
    'match_reasons': reviewReasonsToJson(matchReasons),
    'product_confirmed': productConfirmed,
    'new_product': newProduct == null ? null : newProductToJson(newProduct!),
    'skipped': skipped,
    'user_added': userAdded,
    'user_edited': userEdited,
  };

  factory DraftLine.fromJson(Map<String, Object?> json) {
    final packSize = (json['pack_size'] as num?)?.toInt() ?? 1;
    return DraftLine(
      id: json['id'] as String? ?? '',
      description: ReceiptValue.fromJson<String>(json['description']),
      quantity: ReceiptValue.fromJson<int>(json['quantity']),
      unitPriceCentavos: ReceiptValue.fromJson<int>(json['unit_price']),
      lineTotalCentavos: ReceiptValue.fromJson<int>(json['line_total']),
      packSize: packSize < 1 ? 1 : packSize,
      packSizeFromAlias: json['pack_size_from_alias'] as bool? ?? false,
      code: json['code'] as String?,
      parseReasons: reviewReasonsFromJson(json['parse_reasons']),
      productId: json['product_id'] as String?,
      productName: json['product_name'] as String?,
      matchMethod: MatchMethod.fromName(json['match_method'] as String?),
      candidates: [
        for (final c in (json['candidates'] as List? ?? const []))
          ?MatchCandidate.fromJson(c),
      ],
      matchReasons: reviewReasonsFromJson(json['match_reasons']),
      productConfirmed: json['product_confirmed'] as bool? ?? false,
      newProduct: newProductFromJson(json['new_product']),
      skipped: json['skipped'] as bool? ?? false,
      userAdded: json['user_added'] as bool? ?? false,
      userEdited: json['user_edited'] as bool? ?? false,
    );
  }
}

Map<String, Object?> newProductToJson(NewProductInput input) => {
  'key': input.key,
  'name': input.name,
  'category_id': input.categoryId,
  'sku': input.sku,
  'reference_cost': input.referenceCostCentavos,
  'reference_cost_base_qty': input.referenceCostBaseQty,
  'low_stock_base_qty': input.lowStockBaseQty,
  'profit_percent_bp': input.profitPercentBp,
  'units': [
    for (final u in input.units)
      {
        'unit_id': u.unitId,
        'factor': u.factor,
        'price': u.priceCentavos,
        'barcode': u.barcode,
        'is_base': u.isBase,
        'is_default_sale': u.isDefaultSale,
        'allows_fraction': u.allowsFraction,
      },
  ],
};

NewProductInput? newProductFromJson(Object? json) {
  if (json is! Map) return null;
  final key = json['key'];
  final name = json['name'];
  if (key is! String || name is! String) return null;
  return NewProductInput(
    key: key,
    name: name,
    categoryId: json['category_id'] as String?,
    sku: json['sku'] as String?,
    referenceCostCentavos: (json['reference_cost'] as num?)?.toInt() ?? 0,
    referenceCostBaseQty:
        (json['reference_cost_base_qty'] as num?)?.toInt() ?? 1,
    lowStockBaseQty: (json['low_stock_base_qty'] as num?)?.toInt(),
    profitPercentBp: (json['profit_percent_bp'] as num?)?.toInt(),
    units: [
      for (final u in (json['units'] as List? ?? const []))
        if (u is Map && u['unit_id'] is String)
          NewProductUnitInput(
            unitId: u['unit_id'] as String,
            factor: (u['factor'] as num?)?.toInt() ?? 1,
            priceCentavos: (u['price'] as num?)?.toInt() ?? 0,
            barcode: u['barcode'] as String?,
            isBase: u['is_base'] as bool? ?? false,
            isDefaultSale: u['is_default_sale'] as bool? ?? false,
            allowsFraction: u['allows_fraction'] as bool? ?? false,
          ),
    ],
  );
}
