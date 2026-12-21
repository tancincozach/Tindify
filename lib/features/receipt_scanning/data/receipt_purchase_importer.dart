import 'dart:io';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../purchases/data/purchase_confirm_service.dart';
import '../../purchases/domain/alias_normalization.dart';
import '../domain/receipt_draft_state.dart';
import '../domain/receipt_review.dart';
import 'receipt_draft_store.dart';
import 'receipt_image_store.dart';

/// Turns a reviewed receipt draft into a purchase.
///
/// Order of work, chosen so a crash at any point leaves a recoverable state:
/// 1. write the one kept image (background isolate), 2. confirm the purchase
/// in one transaction (idempotent by scan session id), 3. delete the working
/// files. Files left by a crash between steps are removed by
/// [ReceiptDraftStore.sweepOrphanImages].
class ReceiptPurchaseImporter {
  ReceiptPurchaseImporter(this.db, this.drafts, this.images, this.confirmer);

  final AppDatabase db;
  final ReceiptDraftStore drafts;
  final ReceiptImageStore images;
  final PurchaseConfirmService confirmer;

  Future<PurchaseConfirmationResult> confirm(String draftId) async {
    final existing = await _existingPurchase(draftId);
    if (existing != null) {
      // Already saved (e.g. the app died after the commit): finish the
      // cleanup that the earlier attempt may not have reached.
      await _deleteWorkingImages(draftId);
      return existing;
    }

    final draft = await drafts.getDraft(draftId);
    if (draft == null || draft.status != 'draft') {
      throw const ReceiptImportException(
        'This receipt scan is no longer open.',
        ReceiptImportProblem.scanClosed,
      );
    }
    final state = ReceiptDraftStore.decodeState(draft);
    if (state == null) {
      throw const ReceiptImportException(
        'This receipt has not been read yet.',
        ReceiptImportProblem.notRead,
      );
    }
    if (blockingIssues(state).isNotEmpty) {
      throw const ReceiptImportException(
        'Fix the highlighted lines before confirming.',
        ReceiptImportProblem.blocked,
      );
    }

    String? keptImage;
    if (images.exists(draft.imagePath)) {
      try {
        keptImage = await images.writePurchaseImage(
          draftId: draftId,
          workingRelativePath: draft.imagePath!,
        );
      } catch (_) {
        // The image is a record, not inventory data: a corrupt or unreadable
        // file must not block the purchase. The purchase is saved without it.
        keptImage = null;
      }
    }

    final PurchaseConfirmationResult result;
    try {
      result = await confirmer.confirm(
        toPurchaseDraft(state, scanSessionId: draftId, imagePath: keptImage),
      );
    } catch (_) {
      if (keptImage != null && await _existingPurchase(draftId) == null) {
        await images.deletePurchaseImage(draftId);
      }
      rethrow;
    }
    await _deleteWorkingImages(draftId);
    return result;
  }

  /// Best effort: the purchase is committed, so a file error must never make
  /// it look failed. Leftovers are removed by the next orphan sweep.
  Future<void> _deleteWorkingImages(String draftId) async {
    try {
      await images.deleteDraftImages(draftId);
    } on FileSystemException {
      // Ignored on purpose; see above.
    }
  }

  /// The saved purchase and its lines, for the post-confirmation summary.
  Future<PurchaseSummary?> loadSummary(String purchaseId) async {
    final purchase = await (db.select(
      db.stockPurchases,
    )..where((t) => t.id.equals(purchaseId))).getSingleOrNull();
    if (purchase == null) return null;
    final rows =
        await (db.select(db.stockPurchaseItems).join([
                leftOuterJoin(
                  db.products,
                  db.products.id.equalsExp(db.stockPurchaseItems.productId),
                ),
              ])
              ..where(db.stockPurchaseItems.stockPurchaseId.equals(purchaseId))
              ..orderBy([OrderingTerm.asc(db.stockPurchaseItems.rowId)]))
            .get();
    return PurchaseSummary(
      purchase: purchase,
      lines: [
        for (final row in rows)
          PurchaseSummaryLine(
            item: row.readTable(db.stockPurchaseItems),
            productName: row.readTableOrNull(db.products)?.name,
          ),
      ],
    );
  }

  /// Earlier purchases that look like the same paper receipt: same
  /// normalized supplier name and receipt number, or same receipt date and
  /// printed total. Returns their purchase numbers, oldest first.
  Future<List<String>> findPossibleDuplicates(
    ReceiptDraftState state, {
    String? excludeScanSessionId,
  }) async {
    final number = state.receiptNumber.value?.trim();
    final date = state.receiptDate.value;
    final total = state.totalCentavos.value;
    final supplierKey = normalizeAliasKey(state.supplierName.value ?? '');
    final hasNumber = number != null && number.isNotEmpty;
    final hasDateTotal = date != null && total != null;
    if (!hasNumber && !hasDateTotal) return const [];

    final query = db.select(db.stockPurchases)
      ..where((t) {
        // Receipt numbers are compared normalized in Dart ("OR-001" equals
        // "OR 001"), so the query only narrows to purchases that have one.
        final byNumber = hasNumber ? t.referenceNo.isNotNull() : null;
        final byDateTotal = hasDateTotal
            ? t.receiptDate.equals(date) & t.printedTotalCentavos.equals(total)
            : null;
        if (byNumber != null && byDateTotal != null) {
          return byNumber | byDateTotal;
        }
        return byNumber ?? byDateTotal!;
      })
      ..orderBy([(t) => OrderingTerm.asc(t.occurredAt)]);
    final rows = await query.get();
    final numberKey = normalizeAliasKey(number ?? '');
    return [
      for (final row in rows)
        if (row.scanSessionId != excludeScanSessionId &&
            _isSameReceipt(
              row,
              supplierKey: supplierKey,
              numberKey: numberKey,
              date: date,
              total: total,
            ))
          row.purchaseNo,
    ];
  }

  static bool _isSameReceipt(
    StockPurchase row, {
    required String supplierKey,
    required String numberKey,
    required String? date,
    required int? total,
  }) {
    final rowNumberKey = normalizeAliasKey(row.referenceNo ?? '');
    final rowSupplierKey = normalizeAliasKey(row.supplierName ?? '');
    final sameNumber =
        numberKey.isNotEmpty &&
        rowNumberKey == numberKey &&
        rowSupplierKey == supplierKey;
    final sameDateTotal =
        date != null &&
        total != null &&
        row.receiptDate == date &&
        row.printedTotalCentavos == total;
    return sameNumber || sameDateTotal;
  }

  Future<PurchaseConfirmationResult?> _existingPurchase(String draftId) async {
    final row = await (db.select(
      db.stockPurchases,
    )..where((t) => t.scanSessionId.equals(draftId))).getSingleOrNull();
    if (row == null) return null;
    return PurchaseConfirmationResult(
      purchaseId: row.id,
      purchaseNo: row.purchaseNo,
      computedTotalCentavos: row.totalCostCentavos,
      alreadyConfirmed: true,
    );
  }
}

class PurchaseSummary {
  const PurchaseSummary({required this.purchase, required this.lines});
  final StockPurchase purchase;
  final List<PurchaseSummaryLine> lines;
}

class PurchaseSummaryLine {
  const PurchaseSummaryLine({required this.item, required this.productName});
  final StockPurchaseItem item;
  final String? productName;
}

enum ReceiptImportProblem { scanClosed, notRead, blocked }

/// A receipt that cannot be confirmed in its current state. The English
/// message is for logs; the UI shows a localized text for [problem].
class ReceiptImportException extends ValidationException {
  const ReceiptImportException(super.message, this.problem);
  final ReceiptImportProblem problem;
}
