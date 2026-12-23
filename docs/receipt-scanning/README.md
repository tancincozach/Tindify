# Receipt Scanning and Purchase Import

Scan a printed supplier receipt, review what was read, and record it as a stock purchase. Confirming updates stock and cost in one transaction. The feature works fully offline.

Status: implemented and covered by automated tests. On an Android emulator, real ML Kit OCR plus the parser read a synthetic printed receipt exactly. The parser is still **uncalibrated** on real receipt photos (see [Calibrating the parser](#calibrating-the-parser)). Device checks are listed in [MANUAL_QA.md](MANUAL_QA.md).

## Using it

1. **Inventory → scanner icon** ("Scan Supplier Receipt"). The first screen shows photo tips and any unfinished scans. Each scan is named by its supplier, item count and amount once read ("Not read yet" before that), with its photo. Tap a row to resume it; the bin icon discards it after asking.
2. **Take photo** (system camera) or **Choose from gallery**, then crop and rotate, then preview. **Retake** deletes this photo and opens the same source (camera or gallery) again.
3. **Continue** runs on-device OCR. A readable receipt goes straight on to the review ("Reading receipt…", then "Matching products…"). An unreadable photo offers Retake, and a failure offers Try again.
4. **Review receipt.** The review screen holds:
   - **Receipt details:** supplier, receipt number, date and the photo (tap to zoom). Supplier is one control: type a name or pick a saved supplier from the list under the field. A saved supplier shows a **Saved** badge. Typing a saved supplier's exact name links it.
   - **What blocks saving** ("Fix these first"), when anything does. Each line problem opens that line.
   - **To check / All.** The list opens on the lines that need a look (needs review, unmatched, or blocking). Line numbers always match the printed receipt.
   - **Use N suggested products** confirms every suggested match at once, with Undo.
   - **One card per line**, with a status chip (Matched, Needs review, Unmatched, Manually corrected, Skipped; tap it for the reasons), the product, quantity × pack = stock units, and the line total.
   - **Line actions:** edit, choose product, create product, skip (not inventory), and remove (OCR mistake, with Undo). **Add line** covers lines the OCR missed.
   - **Totals:** printed subtotal, discount, tax and total, VAT on top, and the computed amounts. A subtotal or total that doesn't add up is flagged right there.
   - The bottom button reads **Fix N items first** (and scrolls to the list) while anything blocks saving, and **Review and confirm** once nothing does.
5. **Edit line.** Fields are description, quantity, pack size, price per unit and line total. Below them: stock units and the cost per stock unit. When quantity × price ≠ line total, the app recalculates nothing on its own: the owner picks which value is right. A suggested product can be accepted with **Use suggested product**.
6. **Confirm purchase.** The confirm screen shows:
   - lines, stock units added, existing and new products, skipped lines and the purchase amount;
   - anything that blocks confirmation, each line problem opening its line;
   - every warning: arithmetic, subtotal and total mismatch, VAT added on top, missing, future or ambiguous date, and possible duplicate.

   **Confirm Purchase and Update Inventory** is disabled while anything blocks it. While it waits, it says why: "Checking for duplicate receipts…" or "Saving…".
7. **Purchase saved** replaces the whole scan flow, so Back cannot submit again. Each line shows what was added to stock. **Done** returns to Inventory.

Debug builds add a **Save OCR dump** button to the review screen's app bar, for collecting parser fixtures.

Every edit is saved to SQLite as it is made. If the app is closed at any point, the scan resumes from the first screen at the step it reached:
- review, once the receipt was parsed;
- processing, once OCR text was saved;
- otherwise, the photo preview.

## Architecture

```
lib/features/receipt_scanning/
  domain/        pure Dart: OCR model, parser, matcher, draft state, review rules
  data/          SQLite + files: draft store, image store, OCR service, importer
  presentation/  capture → preview → processing → review → line editor → confirm → saved
lib/features/purchases/
  domain/        purchase draft + validation, cost allocation, alias normalization
  data/          PurchaseConfirmService — the one transaction that changes inventory
```

| Piece | File | Notes |
|---|---|---|
| OCR | `data/receipt_ocr_service.dart` | ML Kit Latin recognizer, closed after each use. Only plain-Dart `OcrResult` leaves the service. |
| Parser | `domain/receipt_parser_service.dart` (+ `receipt_amount_parser`, `receipt_date_parser`, `receipt_row_builder`, `receipt_parser_patterns`) | Rebuilds rows from element boxes, finds the right-aligned amount column, and reads quantity, unit price and line total as integer centavos. Runs in a background isolate (`receiptParseRunnerProvider`). |
| Matching | `domain/product_matcher.dart`, `data/product_matching_service.dart` | Learned alias → SKU/barcode → exact normalized name → fuzzy suggestion → manual. Thresholds are in `domain/matching_thresholds.dart` (uncalibrated). |
| Draft state | `domain/receipt_draft_state.dart` | Versioned JSON (`version: 1`) in `receipt_drafts.draft_state_json`. Each value records where it came from: `read`, `derived`, `entered` or `missing`. |
| Review rules | `domain/receipt_review.dart` | Line reasons and status, blocking issues, warnings, totals, conversion to `PurchaseDraft`. |
| Draft store | `data/receipt_draft_store.dart` | Every write is guarded by `status = 'draft'`. `updateState` does read-modify-write in a transaction. Includes cleanup for drafts without an image and for orphan images. |
| Images | `data/receipt_image_store.dart` | App-private `receipt_images/`, with relative paths. Working copy: `<draftId>/…`. Kept copy: `purchases/<draftId>.jpg`. |
| Importer | `data/receipt_purchase_importer.dart` | Writes the kept image, confirms, then deletes working files. Also does the duplicate lookup and loads the post-confirm summary. |
| Confirm | `features/purchases/data/purchase_confirm_service.dart` | A single transaction, idempotent by `scan_session_id`. |

Decisions beyond the spec:
- **Shared new products:** a product requested from the receipt carries a client `key`. Lines with the same key create **one** product inside the confirm transaction.
- **Units and archived products:** confirm rejects an archived product, or a unit that belongs to another product, with a typed, localized "Line N: …" message. With no unit given, it records the product's base unit.
- **Subtotal check:** a printed subtotal matches if it equals either the sum of the lines or that sum minus the discount (receipts print both styles).
- **Unreadable kept image:** an image that cannot be decoded does not block the purchase. The purchase is saved without an image.
- **Failure messages:** a failed confirmation shows its reason in the on-screen notice rather than a snackbar, because a snackbar would cover the retry button.

## Cost policy, with a worked example

The app's existing moving weighted-average pool (`applyStockIn`) is reused. The line total is what was paid, so it is authoritative.

1. `stock quantity = receipt quantity × pack size`
2. A receipt discount is spread across non-skipped lines in proportion to line total, and leftover centavos go to the largest lines. VAT added on top is spread the same way, with the opposite sign.
3. `net line cost = line total − allocated discount (+ allocated VAT on top)`
4. `purchase unit cost = round_half_up(net line cost ÷ stock quantity)`
5. New average cost: `round_half_up((on-hand value + net line cost) ÷ (on-hand + stock quantity))`, using the on-hand stock read inside the transaction.

Example: a receipt has **1 case × ₱850.00 (pack size 72)** and **1 × ₱150.00**, with a **₱10.00** receipt discount.

- The discount is split ₱8.50 (850/1000 of ₱10) to the case and ₱1.50 to the other line.
- The case's net line cost is ₱850.00 − ₱8.50 = **₱841.50**, for 72 pieces, so each piece costs round(84150 ÷ 72) = round(1168.75) centavos = **₱11.69**.
- Suppose the shop already holds 28 pieces worth ₱308.00 (₱11.00 each). The new average is round((30800 + 84150) ÷ 100) = **₱11.50**.

Past sales keep the cost stored when they were made; nothing already recorded is rewritten.

## Supported receipts and OCR limits

- Printed receipts with a right-aligned amount column: Philippine groceries, distributors and sari-sari suppliers.
  - Quantity and price can appear as `2 @ 75.00`, `x2`, `24PCS`, or as separate columns.
  - Items can span two rows.
  - Item and receipt-level discounts, and `VATABLE/VAT-EXEMPT/VAT` breakdowns are read.
- **Not supported:**
  - handwriting;
  - left-aligned amount columns;
  - European number style (`1.234,56`);
  - weighed (fractional) quantities;
  - one receipt spread across several photos.
- OCR uses the **bundled** Latin model (`com.google.mlkit:text-recognition:16.0.1`), so it works offline from install. Release APK impact measured in Phase 2: **94.2 MB → 126.3 MB (+32.1 MB)**, mostly the native OCR pipeline for each ABI. Building per-ABI APKs or an app bundle reduces the download size.
- Every parser threshold and keyword list is an uncalibrated starting value. They are collected in `receipt_parser_patterns.dart` and `matching_thresholds.dart`.

### Calibrating the parser

1. On a debug build, scan a real receipt, then tap **Save OCR dump** on the processing screen.
2. Pull the dumps with `adb pull /sdcard/Android/data/com.tindify.tindify/files/ocr_dumps`.
3. Copy each `ocr_*.json` into `test/fixtures/receipts/`.
4. Run `flutter test test/unit/receipt_parser_golden_test.dart`. The first run writes `<name>.expected.json` and fails until you have checked it by hand; later runs compare against it.

## Data and migration

Schema **v2 → v3** (`app_database.dart`, `drift_schemas/drift_schema_v3.json`):

- **`stock_purchases`:**
  - New columns: `scan_session_id` (with a partial unique index), `supplier_name`, `receipt_date` (`YYYY-MM-DD`), `printed_subtotal/discount/tax/total_centavos` and `image_path`.
  - `payment_method_id` becomes nullable.
- **`stock_purchase_items`:**
  - New columns: `description`, `receipt_quantity`, `pack_size`, `allocated_adjustment_centavos`, `net_line_cost_centavos`, `purchase_unit_cost_centavos` and `skipped`.
  - Product, unit and total become nullable, for skipped lines.
- **New tables:** `receipt_drafts` and `supplier_product_aliases`.
- **Movements:** confirmed receipts write `PURCHASE` movements with `source_type = 'stock_purchase'`.

`test/database/purchase_migration_test.dart` migrates a real v2 file and checks that every existing row is intact.

### Backup and export

- **Backup:** `.tindify-backup` format **v2** (ADR-0007 amendment) contains the database *and* each purchase's kept receipt photo, both checksummed.
  - Restore swaps the photos in together with the database.
  - v1 backups still restore, and leave the current photos untouched.
  - Working photos of unfinished scans are not backed up.
- **CSV export:** includes `purchases.csv` and `purchase_items.csv`.

## Known limits (out of scope)

- No in-app camera screen.
- No reversing or voiding a confirmed purchase.
- No purchase history screens beyond the post-confirmation summary.
- No supplier management.
- iOS has usage strings only and was not tested.
- No cloud OCR or sync.
- The review cannot yet show each line's strip of the photo. See [LINE_PHOTO_BRIEF.md](LINE_PHOTO_BRIEF.md).

## Commands

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # after table changes
flutter gen-l10n                                            # after ARB changes
flutter analyze
flutter test
# Real on-device OCR (+ parser when <image>.expected.json exists), fixtures served from the host:
adb reverse tcp:8765 tcp:8765
(cd integration_test/fixtures && python3 -m http.server 8765 --bind 127.0.0.1) &
flutter test integration_test/receipt_ocr_test.dart -d <device> \
  --dart-define=RECEIPT_FIXTURES_URL=http://127.0.0.1:8765 \
  --dart-define=RECEIPT_FIXTURE_FILES=synthetic_acme_receipt.jpg
```
