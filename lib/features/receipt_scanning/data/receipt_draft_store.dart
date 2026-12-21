import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/time/clock.dart';
import '../domain/receipt_draft_state.dart';
import 'receipt_image_store.dart';

/// Persistence of scan sessions ("drafts"). A draft is never a purchase and
/// never touches stock.
class ReceiptDraftStore {
  ReceiptDraftStore(this.db, this.ids, this.clock, this.images);

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;
  final ReceiptImageStore images;

  Future<String> createDraft() async {
    final now = clock.now().toUtc();
    final id = ids.next();
    await db
        .into(db.receiptDrafts)
        .insert(
          ReceiptDraftsCompanion.insert(
            id: id,
            status: const Value('draft'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<ReceiptDraft?> getDraft(String id) {
    return (db.select(
      db.receiptDrafts,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Stream<ReceiptDraft?> watchDraft(String id) {
    return (db.select(
      db.receiptDrafts,
    )..where((t) => t.id.equals(id))).watchSingleOrNull();
  }

  Future<List<ReceiptDraft>> unfinishedDrafts() {
    return (db.select(db.receiptDrafts)
          ..where((t) => t.status.equals('draft'))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
  }

  Stream<List<ReceiptDraft>> watchUnfinishedDrafts() {
    return (db.select(db.receiptDrafts)
          ..where((t) => t.status.equals('draft'))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .watch();
  }

  Future<ReceiptDraft?> latestUnstartedDraft() {
    return (db.select(db.receiptDrafts)
          ..where((t) => t.status.equals('draft') & t.imagePath.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<void> setImagePath(String draftId, String? relativePath) async {
    await _updateOpenDraft(
      draftId,
      ReceiptDraftsCompanion(imagePath: Value(relativePath)),
    );
  }

  Future<void> saveOcrJson(String draftId, String rawOcrJson) async {
    await _updateOpenDraft(
      draftId,
      ReceiptDraftsCompanion(rawOcrJson: Value(rawOcrJson)),
    );
  }

  /// Saves the versioned parsed + user-edited state. Returns false when the
  /// draft is no longer open (confirmed or abandoned), so a late edit can
  /// never change a confirmed scan.
  Future<bool> saveDraftState(String draftId, String draftStateJson) =>
      _updateOpenDraft(
        draftId,
        ReceiptDraftsCompanion(draftStateJson: Value(draftStateJson)),
      );

  /// Decodes the draft's review state; null before parsing has run. Throws
  /// [FormatException] when the stored JSON cannot be read.
  static ReceiptDraftState? decodeState(ReceiptDraft? draft) {
    final json = draft?.draftStateJson;
    if (json == null || json.isEmpty) return null;
    return ReceiptDraftState.fromJsonString(json);
  }

  /// Applies [edit] to the saved review state and saves the result. Every
  /// owner edit goes through here, so SQLite always holds the latest state.
  /// Returns false when the draft is not open, has no state yet, or [edit]
  /// returns null (the edit no longer applies, e.g. its line was removed).
  Future<bool> updateState(
    String draftId,
    ReceiptDraftState? Function(ReceiptDraftState current) edit,
  ) async {
    return db.transaction(() async {
      final current = decodeState(await getDraft(draftId));
      if (current == null) return false;
      final next = edit(current);
      if (next == null) return false;
      return saveDraftState(draftId, next.toJsonString());
    });
  }

  /// Abandons an open draft and deletes its working images. A confirmed draft
  /// is never abandoned. Returns whether the draft was open.
  Future<bool> abandonDraft(String draftId) async {
    final changed = await _updateOpenDraft(
      draftId,
      const ReceiptDraftsCompanion(
        status: Value('abandoned'),
        imagePath: Value(null),
      ),
    );
    if (changed) await images.deleteDraftImages(draftId);
    return changed;
  }

  /// Abandons open drafts that never received an image (the app was killed
  /// while the camera was open and nothing was recovered). Returns how many.
  Future<int> abandonDraftsWithoutImage() async {
    final stale = await (db.select(
      db.receiptDrafts,
    )..where((t) => t.status.equals('draft') & t.imagePath.isNull())).get();
    for (final draft in stale) {
      await abandonDraft(draft.id);
    }
    return stale.length;
  }

  /// Deletes image files that no open draft or purchase references: working
  /// folders of confirmed/abandoned drafts (left behind if the app was killed
  /// between the commit and the file cleanup) and unreferenced purchase
  /// images (left behind if a confirmation failed after writing one).
  Future<int> sweepOrphanImages() async {
    final open =
        await (db.selectOnly(db.receiptDrafts)
              ..addColumns([db.receiptDrafts.id])
              ..where(db.receiptDrafts.status.equals('draft')))
            .map((row) => row.read(db.receiptDrafts.id)!)
            .get();
    final referenced =
        await (db.selectOnly(db.stockPurchases)
              ..addColumns([db.stockPurchases.imagePath])
              ..where(db.stockPurchases.imagePath.isNotNull()))
            .map((row) => row.read(db.stockPurchases.imagePath)!)
            .get();
    return images.sweepOrphans(
      openDraftIds: open.toSet(),
      referencedPurchaseImages: referenced.toSet(),
    );
  }

  Future<bool> _updateOpenDraft(
    String draftId,
    ReceiptDraftsCompanion changes,
  ) async {
    final count =
        await (db.update(db.receiptDrafts)
              ..where((t) => t.id.equals(draftId) & t.status.equals('draft')))
            .write(changes.copyWith(updatedAt: Value(clock.now().toUtc())));
    return count == 1;
  }
}
