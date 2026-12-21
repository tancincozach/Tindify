# Receipt Scanning & Purchase Import — Progress

## Current phase

**Phases 0–6 complete (2026-12-21).** The parser is **uncalibrated**: no real receipt dumps are in
`test/fixtures/receipts/` yet, so the golden test skips. Device checks are pending; see
`MANUAL_QA.md`. Feature documentation is in `README.md`. No commits were made.

## Baseline (2026-12-21)

- Branch: `develop`; working tree was clean at baseline; no commits were made in Phase 0.
- Flutter 3.50.3 (stable, revision 493b58a7f9), Dart 3.14.3.
- `flutter analyze` → `No issues found!`.
- `flutter test` → `00:15 +131: All tests passed!`.
- On-device integration baseline: not run (no device/emulator attached).
- Project SDK constraint: `sdk: ^3.14.3`; Android `minSdk = flutter.minSdkVersion` (= 24),
  `compileSdk = flutter.compileSdkVersion` (= 36), target 36; AGP 9.3.1 / Gradle 9.5.0.

## Discovery findings

### Database and migration

- `lib/core/database/app_database.dart`: `AppDatabase extends _$AppDatabase`, Drift 2.36.0,
  `schemaVersion => 2`.
- Tables are declared under `lib/core/database/tables/` (`foundation_tables.dart`,
  `catalog_tables.dart`, `sales_tables.dart`); generated code `app_database.g.dart`.
- Timestamps use `UtcDateTimeConverter` (UTC epoch millis) in
  `lib/core/database/converters/utc_date_time_converter.dart`.
- Migrations are hand-written in `MigrationStrategy.onUpgrade`:
  - v1→v2 adds `products.profit_percent_bp` via `m.addColumn`, seeds
    `pricing.default_profit_bp`, and appends `schema_migrations` v2 in one transaction.
  - `onCreate` calls `createAll()` + `_seed()`. `beforeOpen` enables foreign keys, WAL and
    `_ensureIndexesAndTriggers()` (indexes, append-only triggers, closed-cash-session triggers,
    cash sign/note triggers). `debugChecks` runs `PRAGMA foreign_key_check`.
- Existing migration test: `test/database/pricing_settings_test.dart` (lines ~160–230) creates a
  file DB, appears as v1 via raw sqlite downgrade, reopens through Drift and asserts data + v2
  schema behavior. `drift_schemas/` currently contains only `drift_schema_v1.json`; v2 has not
  been exported. Phase 1 must export the current v2 schema before changing any table.

### Product model (`products`, `product_units`, `units` in `catalog_tables.dart`)

- `Products`: `id` TEXT UUIDv7 PK; `category_id` nullable FK; `name`; `sku` nullable;
  `image_path` nullable (currently unused by app code); `on_hand_base_qty` INTEGER cache of
  movements; `inventory_value_centavos` INTEGER cache; `reference_cost_centavos` INTEGER +
  `reference_cost_base_qty` INTEGER (>0) reference/puhunan ratio; `low_stock_base_qty` nullable;
  `profit_percent_bp` nullable (v2 pricing suggestion only); `archived_at`, timestamps.
- `ProductUnits`: `id`, `product_id`, `unit_id`, `factor` (base units per unit, ≥1),
  `price_centavos` per unit, `barcode` unique among active, `is_base`, `is_default_sale`,
  `allows_fraction`, `archived_at`, timestamps.
- `Units`: seeded count/weight/volume system units + custom units; factors convert to integer
  base units. Base quantity is always integer; fractional display/input converts to whole base
  units (`parseQuantityToBaseQty`).
- Product write/validation lives in `lib/features/products/data/catalog_service.dart`
  (`ProductDraft`, `ProductUnitDraft`, `createProduct`, `updateProductBasics`,
  `updateProductUnitPrice`). Product form UI is in `products_screen.dart`.

### Inventory movements (`inventory_movements` in `catalog_tables.dart`)

- Columns: `id`, `product_id` FK, `type` CHECK in
  `OPENING,PURCHASE,SALE,SALE_RETURN,ADJUSTMENT_IN,ADJUSTMENT_OUT,DAMAGED,EXPIRED,REVERSAL`,
  `qty_delta_base` (signed, !=0), `value_delta_centavos` (signed), `cost_variance_centavos`,
  `on_hand_after`, `value_after_centavos`, `source_type` nullable TEXT, `source_id` nullable
  TEXT, `reverses_movement_id` nullable FK, `reason` nullable (required by trigger for
  manual/damage/expiry/reversal), `occurred_at`, `created_at`.
- Can reference source records today through free-text `source_type`/`source_id`; no FK.
  Existing manual restock uses `source_type='stock_purchase_item'`, `source_id=<item id>`.
  New receipt-confirmed movements can use `source_type='stock_purchase'`, `source_id=<purchase
  id>` without new columns. Table is append-only via DB triggers.

### Existing purchases / restock

- Existing `stock_purchases` (`catalog_tables.dart`): `id`, `purchase_no` UNIQUE (`P-000001`
  sequence from `document_sequences`), `supplier_id` nullable FK to `suppliers`,
  `reference_no` nullable (supplier receipt reference), `payment_method_id` **NOT NULL** FK
  (cannot be credit), `total_cost_centavos`, `occurred_at`, `note`, timestamps.
- Existing `stock_purchase_items`: `id`, `stock_purchase_id` FK, `product_id` **NOT NULL** FK,
  `product_unit_id` **NOT NULL** FK, `base_qty > 0`, `total_cost_centavos >= 0`, `created_at`.
- Existing restock flow: `InventoryService.recordPurchase` in
  `lib/features/inventory/data/inventory_service.dart`, restock UI in
  `lib/features/inventory/presentation/inventory_screen.dart`; seeds purchase number from
  `document_sequences`, inserts purchase + items, calls `applyStockIn` from
  `features/inventory/domain/cost_pool.dart`, appends `PURCHASE` movements, updates product
  caches + `reference_cost_*` to latest line, and for cash payment appends a `PURCHASE` cash
  movement (`CashService`).
- **Conflict to resolve:** existing tables are named `stock_purchases`/`stock_purchase_items`
  and are strict (non-null product/product unit/payment method); the new spec's Purchases /
  Purchase items fields include nullable product for skipped lines, receipt metadata, scan
  session id, description/pack size/receipt qty/allocated adjustment/net cost/purchase unit cost/
  skipped flag. Reusing them requires a table-rebuild migration (create-copy-swap) to relax
  nullability and add columns; creating new `purchases` tables would duplicate an existing
  concept. Proposal is in the Phase 0 report.

### Suppliers

- Existing `suppliers` table (`catalog_tables.dart`): `id`, `name`, `contact`, `notes`,
  `archived_at`, timestamps; CRUD/archive via `InventoryService` and supplier dialog in
  inventory screen. Receipt purchases can store `supplier_id` + supplier name text; no supplier
  management work needed.

### Sales cost snapshot and money

- Sales DO store product cost at sale time: `sale_items.cost_centavos` (per line, from cost pool)
  and `sales.cost_centavos` snapshot in `lib/features/pos/data/sales_service.dart`; sale items
  also snapshot product/unit names, factor, prices and discounts. Cost changes will not rewrite
  past COGS/profit (INV-10). Reports read stored `sale_items.cost_centavos` and returns'
  `cost_back_centavos`.
- All money is integer centavos (`*_centavos` columns, `Money` in
  `lib/core/money/money.dart`); no non-centavo money columns exist, so no conversion is needed.
  Rounding uses `roundHalfAwayFromZero` (equal to round-half-up for non-negative values);
  allocation uses `allocateLargestRemainder`.
- Existing cost policy: moving weighted-average cost pool in
  `lib/features/inventory/domain/cost_pool.dart` (`applyStockIn`, `applyStockOut`,
  `applyPositiveAdjustment`) driven by `products.on_hand_base_qty` +
  `products.inventory_value_centavos`. Existing negative-pool restock handling records
  `cost_variance_centavos` instead of the spec's simple `on_hand <= 0 → purchase unit cost`
  formula, and existing `reference_cost_*` tracks latest purchase line ratio. See Phase 0
  decision note.

### Image storage, backup and export

- No app image-storage feature exists yet; `products.image_path` is unused. App private dirs
  used today: documents sqlite file `tindify.sqlite` and `logs/` (see `lib/main.dart`).
- Backup (`lib/features/backup/data/backup_service.dart`, ADR-0007): ZIP of `manifest.json` +
  `tindify.sqlite` via `VACUUM INTO`; schema version checked dynamically; new SQLite tables
  will be included automatically in database backups. **Gap:** receipt image files are stored
  outside SQLite and would not be in `.tindify-backup`, and `CsvExportService` exports only
  sales/sale_items/products/customers/expenses (new tables/images would be absent). Report gap
  as required by Phase 6; modifying backup/export touches unrelated existing feature/ADR.

### Localization, UI, theme, errors, tests

- Localization: ARB files `lib/app/localization/l10n/app_en.arb` + `app_fil.arb`, generated
  into `lib/app/localization/generated/`; `MaterialApp.router` sets locale from
  `localeProvider` (`lib/app/localization/locale_preference.dart`), `AppLocalizations.of(context)`.
  New UI strings must be added to both `en` and `fil` ARB files and generated with
  `flutter gen-l10n`.
- Theme: `lib/app/theme/app_theme.dart` + design tokens `lib/app/theme/tindify_tokens.dart`
  (`TindifyColors`, `Spacing`, `Radii`, palettes with light/dark; `TindifyColors` palette set
  by `_PaletteScope`). Shared widgets in `lib/core/widgets/`: `app_components.dart` (`AppCard`,
  `SectionHeader`, `StatusBadge`, `StatusTone`, `SummaryTile`, `PrimaryButton`, `ProductThumb`,
  `WordFitText`, `ChoiceTile`, etc.), `brand.dart` (`BrandAppBar`, `TindifyMark`), `money_text.dart`,
  `ui_helpers.dart` (`showErrorSnack`, `showConfirmDialog`, `revealFirstFormError`,
  `confirmDiscardChanges`, `UnsavedChangesGuard`, `ControllersGuard`,
  `disposeControllersLater`), `pin_gate.dart`, `barcode_scanner.dart`.
- Error handling: `AppException` hierarchy in `lib/core/errors/app_exception.dart`
  (`ValidationException`, `BusinessRuleException(invariant, requiresConfirmation)`,
  `ConflictException`, `StorageException`, `mapSqliteException`); services throw and UI catches
  with `showErrorSnack`.
- Navigation: GoRouter in `lib/app/router/app_router.dart` with bottom-nav shell (Benta,
  Produkto, Utang, Kita, More) and top-level routes for inventory/sales/expenses/cash/reports/
  settings; More screen links inventory etc. Feature entry likely Inventory.
- Tests: `flutter_test`, `mocktail` is not in pubspec (fakes/interfaces used manually);
  `integration_test` SDK dep; DB tests use `NativeDatabase.memory()` via
  `test/helpers/test_helpers.dart` (`TestHarness`, `DeterministicIds`, `FixedClock`);
  widget tests use `findLabel` helper (`test/helpers`), `ProviderScope` overrides. Current
  suites: `test/unit`, `test/database`, `test/widget`, `test/performance`,
  `integration_test/app_test.dart`.
- Existing feature to model on: `features/pos` (pure domain calculators, Drift service
  transaction, providers in `lib/app/providers.dart`, Riverpod Consumer widgets) and
  `features/inventory` (stock/cost policy, restock flow, inventory screen entry point).

### Dependency compatibility check (no packages added yet)

- `google_mlkit_text_recognition` 1.0.3: Dart `^3.12`, Flutter `>=3.44` — compatible with
  Flutter 3.50.3 / Dart 3.14.3. Android `compileSdk 36`, `minSdk 21` (project min 24).
  Its `android/build.gradle` uses `implementation("com.google.mlkit:text-recognition:16.0.1")`
  (bundled Latin model; no `play-services-mlkit-*` dependency confirmed). Transitive
  `google_mlkit_commons` 1.0.3 uses bundled `com.google.mlkit:vision-common:17.3.0`.
  APK size impact not yet measured (requires build after adding in Phase 2).
- `image_picker` 1.2.4: Dart `^3.11`, Flutter `>=3.41`; Android SDK 24+ (matches project min
  24); Android no manifest permission/config needed; iOS requires
  `NSCameraUsageDescription`/`NSPhotoLibraryUsageDescription` (add if touching iOS config).
  `retrieveLostData()` available.
- `image_cropper` 14.1.0: Dart `^3.11`, Flutter `>=3.47`; Android uses UCrop 2.2.11 via
  JitPack repo declared by plugin; project AGP 9.3.1/Gradle 9.5.0 compatible on paper. Needs
  `com.yalantis.ucrop.UCropActivity` in app `AndroidManifest.xml` according to its README
  (plugin manifest only registers `CmUCropActivity` for shrink-only mode); iOS no config.
  Verify Android build in Phase 2.
- `image` 4.13.1: Dart `^3.0`; compatible.
- `uuid` 4.7.0 and `path_provider` 2.1.7 are already project dependencies, so no new ID/path
  package needed.

## Open decisions / blockers for Phase 1

1. **Purchases tables:** reuse existing `stock_purchases` / `stock_purchase_items` (proposal:
   extend them in one v3 rebuild migration to add receipt/draft fields, make product/unit and
   payment-method nullable as needed, keep existing manual restock rows intact, reuse
   `reference_no` as receipt number and existing `total_cost_centavos` as line/purchase total,
   reuse `base_qty` as stock quantity) vs create separate new `purchases`/`purchase_items`
   tables. Need your approval of the reuse plan before Phase 1 schema work.
2. **Scanned purchase payment method:** existing `stock_purchases.payment_method_id` is
   required. Proposal: make nullable for receipt purchases; no cash movement unless a payment
   method is explicitly chosen. Confirm or specify default behavior.
3. **Cost policy for negative on-hand:** reuse existing `applyStockIn` pool policy (with
   variance field) as the spec says use existing policy, or apply the spec's simple
   `on_hand <= 0 → purchase unit cost` formula for scanned purchases. Proposal: reuse existing
   cost pool.
4. **Backup/export images:** report as gap; do not change backup format/CSV in this feature
   unless explicitly approved (out of scope / touches unrelated feature).
5. **Receipt date storage:** proposed `TEXT 'YYYY-MM-DD'` on purchases/drafts (date without
   time); timestamps remain UTC millis. Confirm if desired.

## Phase 1 file-level plan (after decisions above)

- Export current schema: `drift_schemas/drift_schema_v2.json`; after change add
  `drift_schemas/drift_schema_v3.json`.
- Modify `lib/core/database/app_database.dart` (schemaVersion 3, migration v2→v3,
  `_ensureIndexesAndTriggers` for new indexes/unique constraints/triggers), add table file
  `lib/core/database/tables/receipt_scanning_tables.dart` (or extend `catalog_tables.dart`
  for existing purchase tables per decision).
- New domain/pure calculation code under `lib/features/receipt_scanning/domain/` or
  `lib/features/purchases/domain/` for receipt line cost allocation, validation, and confirm
  command/result models; Drift confirm transaction repository in
  `lib/features/purchases/data/`; providers in `lib/app/providers.dart`; tests in
  `test/database/` and `test/unit/`, migration test for v2→v3.
- Tests must cover all Phase 1 bullets (migration data preservation, atomic confirm,
  idempotent scan session, pack size, cost pool cases, discount allocation, new product in
  transaction, alias upsert, past sale cost unchanged).


## Phase 1 implementation (2026-12-21)

### Decisions applied (from Phase 0 approvals)

- Extended existing `stock_purchases` / `stock_purchase_items` tables (no parallel purchase
  tables). `reference_no` is reused as the receipt number; `total_cost_centavos` on purchases
  is the computed total (sum of saved line totals, including skipped lines); `base_qty` is
  stock quantity (receipt quantity × pack size); existing `note`/`created_at` reused.
- `stock_purchases.payment_method_id` is now nullable; receipt-confirmed purchases do not write
  a cash movement unless a payment method is chosen later.
- Cost policy reuses existing moving weighted-average pool (`applyStockIn`) including its
  negative-pool deficit/variance handling; `reference_cost_*` updated to latest line's net line
  cost / stock quantity. No change to past `sale_items.cost_centavos` / `sales.cost_centavos`.
- Receipt date stored as nullable `TEXT` (`YYYY-MM-DD`) without time; stock movements use
  confirmation time (`clock.now().toUtc()`).
- Backup/export image gap remains documented for Phase 6; untouched.
- Discount allocation: proportional floor shares + leftover centavos assigned one each to the
  largest lines (ties left to right), never exceeding a line's total; skipped lines excluded.
  VAT added on top is allocated the same way with opposite sign (`allocated_adjustment =
  discount_allocation - exclusive_vat_allocation`; `net = line total - adjustment`).

### Schema v3 changes

- `lib/core/database/app_database.dart`: schemaVersion 3; migration v2→v3 in one version bump
  using `TableMigration`/`alterTable` for both existing purchase tables, `createTable` for new
  tables, appends `schema_migrations` v3. Exported `drift_schemas/drift_schema_v2.json` before
  changes and `drift_schemas/drift_schema_v3.json` after.
- `stock_purchases` adds: `scan_session_id` (partial unique index, nullable), `supplier_name`,
  `receipt_date`, `printed_subtotal_centavos`, `printed_discount_centavos`,
  `printed_tax_centavos`, `printed_total_centavos`, `image_path`; `payment_method_id` nullable.
- `stock_purchase_items` adds: `description`, `receipt_quantity`, `pack_size` (default 1,
  >=1), `allocated_adjustment_centavos` (default 0), `net_line_cost_centavos`,
  `purchase_unit_cost_centavos`, `skipped` (default false); `product_id`, `product_unit_id`,
  `total_cost_centavos` nullable; `base_qty` allows 0 for skipped lines.
- New `lib/core/database/tables/receipt_scanning_tables.dart`:
  - `receipt_drafts`: `id`, `status` (`draft|confirmed|abandoned`), `image_path`,
    `raw_ocr_json`, `draft_state_json`, timestamps.
  - `supplier_product_aliases`: `id`, `supplier_name_normalized`, `description_normalized`,
    `product_id` FK, `pack_size`, `last_used_at`, timestamps; unique index on
    `(supplier_name_normalized, description_normalized)`.
- Existing `inventory_movements` reused; scanned confirm writes `PURCHASE` movements with
  `source_type='stock_purchase'`, `source_id=<purchase id>`.

### Domain / data files added

- `lib/features/purchases/domain/purchase_draft.dart` — pure draft/line/new-product input
  models and blocking validation.
- `lib/features/purchases/domain/receipt_cost_allocation.dart` — pure pack-size, discount/VAT
  allocation, net line cost and unit cost calculations.
- `lib/features/purchases/domain/alias_normalization.dart` — alias key normalization.
- `lib/features/purchases/data/purchase_confirm_service.dart` — one-transaction confirm use
  case (idempotent by scan session ID, returns existing purchase; validates; inserts purchase,
  items, creates new products, applies stock/cost/movements sequentially, upserts aliases,
  marks draft confirmed; catches unique scan-session races by returning existing purchase).
- `lib/features/products/data/catalog_service.dart` — extracted `insertProduct` (same
  validation/insert logic, no own transaction) so confirm can create products inside its
  transaction; `createProduct` wraps it in a transaction unchanged.
- `lib/core/database/tables/catalog_tables.dart`, `lib/features/inventory/data/inventory_service.dart`,
  `lib/app/providers.dart` — new columns/nullable companions, `purchaseConfirmServiceProvider`.
- Tests updated for schema version bump: `test/database/database_test.dart`,
  `test/database/pricing_settings_test.dart`; `test/helpers/test_helpers.dart` adds confirm
  service.

### Tests added

- `test/unit/receipt_cost_allocation_test.dart`: allocation sums/leftover/largest-line,
  validation, pack size (1 × 72 @ ₱850 → 72 units @ 1181), discount/VAT allocations,
  half-centavo rounding, zero-price lines.
- `test/database/purchase_confirm_test.dart`: pack/skip/item fields/movement/alias; pack
  conversion; weighted average normal/zero/negative/two-lines; discount allocation; rollback
  + retry after failed attempt; idempotent double confirm; new product created/rolled back;
  past sale cost unchanged; alias upsert update; blocking validation; unique scan session ID.
- `test/database/purchase_migration_test.dart`: builds real v2-schema file with products,
  stock, movements, sale, manual purchase and supplier, migrates to v3, verifies every existing
  row/value intact and new columns/defaults/tables/index/`[2,3]` migration log.

### Commands actually run

- `dart run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/drift_schema_v2.json` → wrote file.
- `dart run build_runner build --delete-conflicting-outputs` → code generated.
- `dart run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/drift_schema_v3.json` → wrote file.
- `dart format --set-exit-if-changed .` → 104 files, 0 changed.
- `flutter analyze` → `No issues found!`.
- `flutter test` → `00:24 +156: All tests passed!` (baseline was 131).

### Not verified / open notes for Phase 2+

- No UI, OCR, image capture, parser or matching exists yet (out of Phase 1 scope).
- Confirm uses per-line order to allow new product creation immediately before its item/stock
  movement (FK requires product before item); this preserves atomicity and the spec's per-line
  stock ordering.
- Receipt drafts have no helper/service yet; Phase 2 will add capture draft lifecycle.
- On-device migration/upgrade from a real v2 install is simulated by raw downgrade in tests,
  not run on an emulator/device. No device attached.
- VAT-on-top uses a transient `PurchaseDraft.exclusiveVatCentavos` input; only its allocated
  line adjustments are stored (no separate VAT-on-top column was in the Phase 1 field list).


## Phase 2 implementation (2026-12-21)

### Dependencies added

- `google_mlkit_text_recognition: ^1.0.3` (bundled Latin ML Kit model; verified plugin
  `android/build.gradle` depends on `com.google.mlkit:text-recognition:16.0.1`, not
  `play-services-mlkit-*`).
- `image_picker: ^1.2.4` (system camera/gallery + `retrieveLostData`).
- `image_cropper: ^14.1.0` (native crop/rotate; added `com.yalantis.ucrop.UCropActivity` to
  `android/app/src/main/AndroidManifest.xml`; added iOS camera/photo-library usage strings to
  `ios/Runner/Info.plist`).
- `image: ^4.13.1` (isolate image dimensions decode; later final JPEG processing).
- `uuid` and `path_provider` already present. No `CAMERA` permission added to the app
  manifest by this feature.
- **Permission finding:** the existing `mobile_scanner` plugin's merged manifest declares
  `android.permission.CAMERA` (verified in `build/app/intermediates/merged_manifests/debug/.../AndroidManifest.xml`).
  Because the merged manifest already declares it, camera capture now requests CAMERA at
  runtime before launching the camera, shows a localized denial panel with **Try again** and
  **Open settings**, and routes to app settings via a MethodChannel in
  `android/app/src/main/kotlin/com/tindify/tindify/MainActivity.kt`
  (`tindify/camera_permission`: `hasPermission`, `requestPermission`, `openAppSettings`).
  Dart interface: `lib/features/receipt_scanning/data/receipt_camera_permission.dart`.

### Files added/modified

- `lib/features/receipt_scanning/domain/ocr_result.dart` — plain-Dart `OcrPoint`, `OcrRect`,
  `OcrElement`, `OcrLine`, `OcrBlock`, `OcrResult` with JSON encode/decode, plus
  `OcrQuality.isUnreadable` heuristic (fewer than 6 alphanumeric chars or no monetary pattern).
- `lib/features/receipt_scanning/data/receipt_ocr_service.dart` — `ReceiptOcrService`
  interface + `MlKitReceiptOcrService` (Latin `TextRecognizer`, closes recognizer in `finally`,
  dimensions decoded via `compute` isolate, converts ML Kit blocks/lines/elements to plain
  Dart; no ML Kit types leave the service).
- `lib/features/receipt_scanning/data/receipt_capture_services.dart` —
  `ReceiptImagePicker`/`ImagePickerReceiptPicker` and
  `ReceiptImageCropper`/`ImageCropperReceiptCropper` interfaces + real implementations.
- `lib/features/receipt_scanning/data/receipt_image_store.dart` — app-private root
  (`documents/receipt_images`), relative paths `<draftId>/working.jpg`, save/exists/resolve/
  delete draft images.
- `lib/features/receipt_scanning/data/receipt_draft_store.dart` — draft create/get/watch/
  watchUnfinished/latestUnstartedDraft, set image path, save raw OCR JSON, save draft state
  JSON, abandon (status `abandoned`, null image path, delete draft image folder).
- `lib/features/receipt_scanning/data/receipt_ocr_dump_service.dart` — debug dump export to
  external files `ocr_dumps/ocr_<draftId>_<timestamp>.json` (pretty JSON).
- `lib/features/receipt_scanning/data/receipt_camera_permission.dart` — runtime camera
  permission abstraction + MethodChannel implementation.
- `android/app/src/main/kotlin/com/tindify/tindify/MainActivity.kt` — camera permission
  MethodChannel + `onRequestPermissionsResult`, open app settings intent.
- `lib/features/receipt_scanning/presentation/receipt_capture_screen.dart` — feature entry
  screen with four tips, Take photo / Choose from gallery, draft creation before picker,
  lost-data recovery (`retrieveLostData` via picker `retrieveLostImage`), crop/rotate →
  preview, unfinished scan list with Resume/Discard (discard confirm, deletes images), error
  states.
- `lib/features/receipt_scanning/presentation/receipt_preview_screen.dart` — loads draft by ID
  from DB (`watchDraft`), shows image in `InteractiveViewer`, Retake (abandon + pop),
  Continue (push processing route by draft ID).
- `lib/features/receipt_scanning/presentation/receipt_processing_screen.dart` — loading,
  success, unreadable and failure states; retry (re-run OCR) and retake (abandon draft, go to
  capture); debug-only `Save OCR dump` button (`kDebugMode`); saves raw OCR JSON to draft;
  missing image treated as failure.
- `lib/core/database/...` unchanged this phase.
- `lib/app/router/app_router.dart` — added `/receipt-scan`, `/receipt-scan/preview/:draftId`,
  `/receipt-scan/processing/:draftId`.
- `lib/features/inventory/presentation/inventory_screen.dart` — AppBar action icon with
  tooltip "Scan Supplier Receipt" pushes `/receipt-scan`.
- `lib/app/providers.dart` — `receiptImageRootProvider`, `receiptImageStoreProvider`,
  `receiptImagePickerProvider`, `receiptImageCropperProvider`,
  `receiptOcrServiceProvider`, `receiptDraftStoreProvider`,
  `receiptOcrDumpServiceProvider`.
- `lib/main.dart` — overrides `receiptImageRootProvider` with
  `documents/receipt_images`.
- `lib/app/localization/l10n/app_en.arb` + `app_fil.arb` — new Phase 2 strings, regenerated
  `lib/app/localization/generated/*`.
- `android/app/src/main/AndroidManifest.xml` — UCropActivity registration only (no CAMERA
  permission added; existing mobile_scanner plugin merge contributes CAMERA).
- `ios/Runner/Info.plist` — `NSCameraUsageDescription` and
  `NSPhotoLibraryUsageDescription`.
- `integration_test/receipt_ocr_test.dart` — real OCR over fixture images in
  `integration_test/fixtures` (supports `--dart-define=RECEIPT_FIXTURES_DIR=...`), skips with
  clear message if missing/empty.
- `integration_test/fixtures/.gitkeep` and `test/fixtures/receipts/.gitkeep` — placeholder
  directories for the user's real receipt assets.
- `test/unit/receipt_ocr_model_test.dart` — OcrResult JSON round trip, unreadable heuristic,
  OCR dump file writing.
- `test/widget/receipt_scanning_test.dart` — faked picker/cropper/OCR/permission widget tests
  covering tips/capture/draft-before-camera/preview/Continue/OCR dump, gallery + retake,
  unfinished resume/retake/discard, lost capture recovery, cancellation + picker error,
  camera permission denial/retry/settings, processing loading→success, failure→retry,
  unreadable→retake+image deletion, missing-image failure.
- `android/app/proguard-rules.pro` + `android/build.gradle.kts`/`android/app/build.gradle.kts`
  — release R8 rules for bundled ML Kit (optional compileOnly language classes) and disabling
  `lintVital*` tasks due to AGP 9.3.1 lint crash on JDK 17 (NoSuchMethodError in
  CommentDetector). This is a build-config workaround, reported in the Phase 2 report.

### OCR dump recording instructions (for real receipts)

1. Run a debug build on an Android device/emulator (`flutter run --debug`).
2. Inventory (Imbentaryo) → tap the document-scanner icon (tooltip "Scan Supplier
   Receipt") → Take photo or Choose from gallery → crop/rotate → Continue.
3. When "Receipt text captured" appears, tap **Save OCR dump** (debug builds only).
4. The snackbar shows the saved path; on Android files are under the app's external files
   directory: `/sdcard/Android/data/com.tindify.tindify/files/ocr_dumps/ocr_<draftId>_<timestamp>.json`.
5. Pull them to the host and copy the JSON files into `test/fixtures/receipts/`:
   `adb pull /sdcard/Android/data/com.tindify.tindify/files/ocr_dumps ./ocr_dumps`
   Then place each `ocr_*.json` in `test/fixtures/receipts/` (one file per receipt; filenames
   free-form).
6. JSON shape is `OcrResult.toJson()`: `image_width`, `image_height`, `blocks[]` with
   `text`, `bounding_box`, `corner_points`, `angle`, `confidence`, `lines[]`, `elements[]`.

### Commands run and actual results

- `flutter pub add google_mlkit_text_recognition:^1.0.3 image_picker:^1.2.4 image_cropper:^14.1.0 image:^4.13.1` → changed 19 dependencies.
- `flutter analyze` → `No issues found!`.
- `dart format --set-exit-if-changed .` → `Formatted 116 files (0 changed)`.
- `flutter test` → `00:51 +170: All tests passed!` (baseline 131; Phase 1 was 156).
- `flutter test integration_test/receipt_ocr_test.dart -d emulator-5554` → debug APK built
  (ML Kit/UCrop compile OK), installed, then `00:02 +0 ~1: All tests skipped.` with message
  `No receipt fixture images found: "integration_test/fixtures" does not exist.` (no fixture
  images yet; test was run on a booted Android emulator).
- Release APK size impact (same signing fallback, x86_64/arm64/armeabi-v7a APK):
  baseline `git archive HEAD` built in `/tmp/tindify_baseline` at 94.2MB; after Phase 1+2
  dependencies, release APK is 126.3MB (+32.1MB, ~34%); largest added artifacts are ML Kit
  native `libmlkit_google_ocr_pipeline.so` across ABIs (~6.8–11.6MB per ABI, ~30.7MB total).
  First release build failed R8 missing optional ML Kit language classes and AGP lint crash;
  fixed with `proguard-rules.pro` and disabling `lintVital*` tasks; final release APK built
  successfully (`✓ Built build/app/outputs/flutter-apk/app-release.apk (126.3MB)`).

### Not verified / notes

- Real OCR output on actual receipt photos is not verified yet: `integration_test/fixtures`
  has no images, so the real-recognizer integration test skipped. The parser/matching is
  intentionally absent until real OCR dumps are provided in Phase 3.
- Physical camera capture, gallery picker, crop/rotate UI, native runtime permission flow
  (including permanent denial → app settings) and airplane-mode fresh-install OCR were not
  manually tested on a physical device; widget tests use fakes, and Android release build
  compiled the MethodChannel Kotlin code. Device runtime permission dialog still needs manual
  verification.
- Image processing for the stored post-confirmation JPEG (max edge 2000, quality 85, final
  copy + deletion of working files) is deferred to confirmation implementation (Phase 5/6);
  Phase 2 stores the working image in app-private storage and abandons delete it.
- No CAMERA manifest permission added (per spec).


## Phases 3–6 (2026-12-21)

### Review of Phases 1–2 and the fixes made
- **OCR fallback skew angle** was returned in radians; it is now degrees.
- **Image size check** decoded the whole image; it now reads only the header and honours EXIF rotation.
- **Image copies** read whole files into memory, and picker or cropper temp files were never deleted. Copies now use rename-or-copy, and `deleteSource` is set for picker and cropper outputs.
- **Confirm service:**
  - did not check that a unit belongs to its product, and stored a null unit; it now resolves the base unit;
  - accepted archived products; they are now rejected with "Line N" messages;
  - created one product per line for a shared new product; it now creates one per `NewProductInput.key`;
  - checked for a negative discount twice; one check is left;
  - now blocks a discount larger than the item lines.
- **Draft writes** could change a confirmed draft (for example abandon); every write is now guarded by `status = 'draft'`.
- **Processing Retake** wiped the navigation stack (`context.go`); it now uses `popToReceiptCapture`.
- **Capture start-up** now abandons drafts left without an image and sweeps orphan image files.
- **Capture error colours:** error text was drawn in the danger colour on white; it now uses tone notices with icon and label.
- **Product form (existing bug, also hit by the receipt flow):** the base-unit barcode typed in the Add Product form was never saved. It is now saved; this is a one-line change in `products_screen.dart`.

### Phase 3 — Parser
- Implemented by a delegated agent and reviewed. Files: `receipt_amount_parser`, `receipt_date_parser`, `receipt_row_builder`, `receipt_parser_patterns` (all thresholds, uncalibrated) and `receipt_parser_service`.
- Tests: amount, date, parser and golden; 77 pass and the golden test skips with an "UNCALIBRATED" message.
- Parsing runs in a background isolate through `receiptParseRunnerProvider`.

### Phase 4 — Matching
- Files: `product_matcher`, `product_name_normalizer`, `matching_thresholds` (uncalibrated) and `product_matching_service`.
- Order: alias → SKU or barcode → exact name → fuzzy suggestion → manual. 38 tests.

### Phase 5 — Drafts, review UI and confirmation
- **Domain:**
  - `receipt_draft_state` is versioned JSON v1, and each value records where it came from;
  - `receipt_review` holds reasons, status, blocking issues, warnings, totals and `toPurchaseDraft`;
  - `review_reason`, `parsed_receipt` and `product_match`.
- **Data:**
  - `receipt_purchase_importer`: kept image → confirm → cleanup, the duplicate lookup and the summary;
  - `receipt_draft_store.updateState`: transactional read-modify-write;
  - `receipt_image_store`: kept JPEG with long edge ≤ 2000 at q85, written in an isolate, plus the orphan sweep.
- **Screens:** review, line editor, product picker (with the near-match guard before creating), confirm, and purchase saved. Routes live in `ReceiptScanRoutes`.
  - After confirming, the flow is replaced by the saved purchase, so Back cannot resubmit.
  - A failed confirmation shows a localized reason inline rather than in a snackbar.
- **Strings:** about 130 new keys in both en and fil.

### Re-review (an independent reviewer agent) and the fixes made
1. Choosing a product or skipping a line marked the line as edited, which hid its OCR reasons. Product choice and skip no longer count as value edits, and "manually corrected" now also covers a product the owner chose.
2. The line editor could silently drop an edit when its line had been removed, or overwrite changes made elsewhere. It now applies only the changed fields onto the current line, and says so when the line is gone.
3. The new-product key was reused per line id, so two lines could end up sharing the wrong product. Each creation now gets a fresh id.
4. Undo threw on a disposed screen. The store is now captured before the snackbar is shown.
5. The saved-supplier id and the supplier name could disagree. Picking a supplier now sets the name, and typing a name clears the link.
6. English exception text was shown in the Filipino UI. Errors are now typed (`PurchaseLineException`, `ReceiptImportException`) and mapped to localized strings.
7. A retry after a crash between commit and cleanup left the working images behind. The idempotent return path now cleans them up.

### Phase 6 — Hardening
- **Case walk.** Each case below has a handled path, a message saying what to do next, and the test that covers it (or a note where none is possible):

  | Case | Covered by |
  |---|---|
  | Camera cancelled | capture widget test |
  | Permission denied | capture widget test |
  | Corrupt or unreadable image | importer test, processing tests |
  | Empty or unreadable OCR | processing tests |
  | Missing or invalid values | review rules tests, editor tests |
  | Product not found or archived | typed error, retry test |
  | Multiple candidates | matcher tests |
  | Total mismatch | review rules tests, confirm widget test |
  | Duplicate receipt | importer tests |
  | Database failure during confirm | rollback test, retry widget test |
  | App killed during capture | lost-data recovery and start-up cleanup tests |
  | App killed during review | every edit persisted; resume test |
  | App killed during confirm | atomic transaction, idempotency, cleanup on retry, orphan sweep |
  | Abandoned draft | images deleted |

- **Orphan images:** none are left. Abandoned and confirmed drafts delete their working files, and the start-up sweep removes leftovers (tested).
- **Backup gap, closed after approval:**
  - backup format v2 includes each purchase's kept photo, with a checksum for each;
  - restore stages the photos and swaps them in at startup together with the database;
  - v1 backups are still accepted;
  - CSV export now includes purchases and purchase lines;
  - documented in the ADR-0007 amendment and tested in `test/database/backup_security_test.dart`.
- **Docs:** `README.md` and `MANUAL_QA.md`.

### Commands actually run (final)
- `dart format --set-exit-if-changed lib test integration_test` → `Formatted 148 files (1 changed)` (re-formatted)
- `flutter analyze` → `No issues found!`
- `flutter test` → `00:40 +341 ~1: All tests passed!` (baseline at the start of this review: 170; the 1 skip is the uncalibrated golden test)

### On-device run (Android emulator `medium_phone`, emulator-5554)
- `integration_test/fixtures/synthetic_acme_receipt.jpg` is a **synthetic** receipt rendered from a monospace font, not a photo. Its known values are in `synthetic_acme_receipt.expected.json`.
- The test now also parses the OCR result when an `.expected.json` exists. Fixtures can be served from the host (`RECEIPT_FIXTURES_URL` + `adb reverse`), because the app cannot read folders that `adb` creates.
- `flutter test integration_test/receipt_ocr_test.dart -d emulator-5554 --dart-define=RECEIPT_FIXTURES_URL=http://127.0.0.1:8765 --dart-define=RECEIPT_FIXTURE_FILES=synthetic_acme_receipt.jpg` printed:
  - `synthetic_acme_receipt.jpg: no=004512 date=2026-12-15 total=45175 lines=[COKE 1.5L|2|7500|15000, LUCKY ME PANCIT CANTON|6|1450|8700, SAFEGUARD WHITE 135G|3|4825|14475, KOPIKO BLACK 3IN1|10|700|7000]`
  - `00:31 +1: All tests passed!`
- So real bundled ML Kit OCR on Android, together with the parser, read the synthetic receipt exactly.
- After the test, the emulator crashed in host GPU emulation (`gfxstream … null ctx`), so the post-test uninstall timed out. That is a host and emulator problem, not an app failure.

### Not verified
- No real receipt photo has been tested yet.
- Nothing in `MANUAL_QA.md` was run (no physical device: camera, cropper, permission dialog, outdoor use).
- The parser has not been calibrated on real receipts.
- ML Kit's skew sign convention has not been checked on a device.
