# Tindify — Offline-First Receipt Scanning and Purchase Import

## Role

You are the senior Flutter engineer responsible for adding a **Receipt Scanning and Purchase Import** feature to Tindify. Treat this as production work on a live app whose data exists only on the user's phone.

Save this document as `docs/receipt-scanning/SPEC.md` in Phase 0 and treat that file as the source of truth for the rest of the work. Re-read it at the start of every phase.

---

## 1. Product context

**Application:** Tindify — "Your Store. Smarter."
**Users:** Sari-sari store owners, small groceries and neighborhood retailers in the Philippines. Typical devices are low-RAM Android phones, often used in bright light and frequently offline.

**Existing stack (do not replace or duplicate any of it):**
- Flutter / Dart, Android-first
- Riverpod for state, GoRouter for navigation
- Drift / SQLite for persistence
- Material 3

**What the feature does:** the owner photographs a printed supplier receipt, the app reads it on-device, the owner reviews and corrects the result, and on explicit confirmation the app records a purchase, adds stock, updates product cost and writes auditable stock movements.

---

## 2. Non-negotiables

These override everything else in this document.

1. **No inventory or cost change without explicit user confirmation.** OCR output is a suggestion, never a write.
2. **Confirmation is one SQLite transaction.** Purchase, purchase items, new products, stock, cost, movements and aliases all commit together or not at all.
3. **Confirming twice never applies stock twice,** including after a crash or app kill mid-confirmation.
4. **Money is integer centavos end to end.** No `double` anywhere on the path from receipt text to database. Parse amount strings directly to centavos.
5. **Never invent a value.** Every extracted field is one of: *read* from the receipt, *derived* by arithmetic from other read fields, *entered* by the user, or *missing*. Derived and missing fields are shown as such.
6. **The schema migration must not lose or alter existing data.** There is no server copy.
7. **Everything works offline,** including the first scan after install.
8. **Never report something as verified that you did not run.** See section 9.

---

## 3. How to work

### Phases and stop gates

Work through the phases in section 5 in order. **Stop at the end of every phase** and post a phase report, then wait for me to say continue. Do not start the next phase on your own.

Each phase report contains:
- What was built, and the files created or modified.
- Commands you ran and their actual results.
- What is **not** verified and why.
- Decisions you made that this spec did not cover, and open questions.

Keep `docs/receipt-scanning/PROGRESS.md` updated with the current phase, completed work and decisions, so a fresh session can resume from it.

### Repository rules

- The working tree may contain uncommitted work from OpenCode or other contributors. Preserve it.
- Do not commit, push, stash, reset, rebase or discard anything. Leave all changes in the working tree for me to review.
- Do not modify unrelated features. If this feature cannot be built correctly without changing another feature, stop and report instead of changing it.
- Do not introduce another database, state-management library or architectural pattern.
- Follow the structure, naming, error handling, theming, localization and testing conventions of the most similar existing feature. Do not impose a new folder layout.

### When something this spec assumes does not exist

This spec refers to existing models (products, stock movements, suppliers, sales). Verify each one in Phase 0. If something is missing or works differently from what this spec assumes, **report it in the Phase 0 report with a proposal and wait.** Do not silently build a substitute and do not silently skip the requirement.

### Dependencies

You may add these, at versions compatible with the project's Flutter and Dart SDK constraints:

| Package | Purpose |
|---|---|
| `google_mlkit_text_recognition` | On-device OCR, Latin script |
| `image_picker` | System camera capture and gallery import |
| `image_cropper` | Native crop and rotate screen |
| `image` | Downscaling the stored copy only, inside a background isolate |
| `uuid` | Scan session IDs, if the project has no ID generator already |
| `path_provider` | Only if not already present |

Anything else: ask first. No cloud OCR. Do not use ML Kit's document scanner (it depends on a Google Play services download at first use).

---

## 4. Decisions already made

Do not revisit these. If one turns out to be impossible in this codebase, stop and report.

### Capture
- v1 uses the **system camera through `image_picker`** plus gallery import. No custom camera screen.
- Show a short tips screen before launching the camera (flat surface, good light, whole receipt in frame, fill the frame).
- After capture the user crops and rotates in `image_cropper`, sees a preview, and can retake.
- Create the draft row (below) **before** launching the camera, and call `ImagePicker().retrieveLostData()` when the feature starts so a capture is recovered if Android killed the activity.
- Do not add the `CAMERA` permission to the manifest for this feature. If the manifest already declares it for another feature, request it before launching capture and handle denial with a retry and a route to app settings.

### OCR
- Use the **bundled** Latin model so OCR works offline from install. Confirm in the plugin's Android `build.gradle` that the pinned version depends on `com.google.mlkit:text-recognition` (bundled) and not the `play-services-mlkit-*` variant. Report the APK size impact.
- Printed receipts only. Do not claim handwriting support anywhere.
- Run OCR on the cropped image at full resolution. Do not downscale or apply contrast filters before OCR.
- Close the recognizer when done.

### Images
- Store images in the app's private directory, never in SQLite. Store paths relative to that directory.
- After confirmation keep exactly one copy per purchase: JPEG, long edge at most 2000 px, quality 85. Delete all working files.
- Abandoning a draft deletes its images.

### Units and quantity
- Each line has a **pack size** (stock units per purchased unit), default 1. Example: 1 case of 72 at ₱850.00 adds 72 pieces at ₱11.81 each.
- `stock quantity = receipt quantity × pack size`.
- Quantities are integers unless the existing product model already supports decimals; then follow the product's unit configuration.

### Cost
- If the app already has a cost policy, use it and report what it is. Otherwise use weighted average as defined here.
- **The line total is authoritative** — it is what was paid. Unit cost is derived from it.
- Printed prices are treated as VAT-inclusive. VAT lines on a receipt are a breakdown, not an addition. If the arithmetic shows VAT was added on top, flag the receipt and spread the VAT across lines the same way as discounts, with the opposite sign.
- A receipt-level discount is spread across non-skipped lines in proportion to line total. Give leftover centavos to the largest line so the parts sum exactly.
- `net line cost = line total − allocated discount (+ allocated exclusive VAT)`.
- `purchase unit cost = round_half_up(net line cost ÷ stock quantity)`.
- Weighted average, in integer math, using on-hand stock read **inside** the transaction:
  - on-hand > 0: `new cost = round_half_up((on_hand × old cost + net line cost) ÷ (on_hand + stock quantity))`
  - on-hand ≤ 0: `new cost = purchase unit cost`
- Zero-price lines (free goods) are allowed and flagged for review.
- Never rewrite the cost stored on past purchases or past sales.

### Totals and validation
- **Blocking** (confirmation disabled): any non-skipped line without a confirmed product, with quantity ≤ 0, with a missing or negative line total, or with pack size < 1; and a purchase with zero non-skipped lines.
- **Warning only** (shown on the confirmation screen, user may proceed): quantity × unit price ≠ line total by more than 1 centavo; sum of lines ≠ printed subtotal or total; missing or future receipt date; possible duplicate receipt.
- Store both the printed total and the computed total.

### Skipped vs removed lines
- **Skipped** lines are real receipt lines that are not inventory (bags, delivery fee, personal items). They are saved as purchase items with no product and no stock movement, so the purchase reconciles with the paper.
- **Removed** lines are OCR mistakes. They are dropped.
- The user can **add a line** the OCR missed.

### Idempotency and duplicates
These are two separate problems.
- **Same confirmation applied twice:** each scan session has a client-generated UUID. `purchases.scan_session_id` is UNIQUE. The confirm use case first looks up the session ID and returns the existing purchase if found; a constraint violation on insert is handled the same way. Disabling the button is UX only.
- **Same paper receipt scanned again:** extract the receipt or invoice number. Warn when an existing purchase has the same normalized supplier name and receipt number, or the same receipt date and printed total. The user may override.

### Drafts
- A scan session is persisted from the moment it starts: status (`draft`, `confirmed`, `abandoned`), image path, raw OCR result, parsed and user-edited state (versioned JSON), timestamps.
- Every user edit is saved to the draft. Screens take the **draft ID** as a route parameter and load from SQLite; do not pass parsed objects through GoRouter `extra`.
- The feature entry point offers to resume an unfinished draft or discard it.
- A draft is never a purchase and never touches stock.

### Product matching
- Order: learned alias → exact SKU or barcode if printed → exact normalized name → fuzzy suggestion → manual.
- **Learned aliases:** when a purchase is confirmed, save each (normalized supplier name, normalized receipt description) → (product, pack size) pair inside the same transaction. On later scans an alias match is applied automatically, with pack size prefilled.
- Alias and exact matches are assigned automatically. Fuzzy matches are **suggestions**: preselect the best candidate, mark the line "Needs review", and require the user to confirm or change it. Show other candidates when there are several.
- Put thresholds in one constants file and document them as uncalibrated starting values.
- Creating a new product reuses the existing product form and validation; the receipt has no selling price, so the user supplies it. The product is created inside the confirm transaction, not before. Before offering "create new", show near matches so duplicates are not created by accident.
- Two receipt lines may map to the same product; process them in order.

### Review status
Do not produce a single numeric confidence. Each line and each receipt-level field carries a set of **reasons**, and the UI shows why something needs attention. At minimum:

`arithmeticMismatch`, `derivedValue`, `missingQuantity`, `missingUnitPrice`, `missingLineTotal`, `lowOcrConfidence`, `normalizedDigits`, `fuzzyMatch`, `multipleCandidates`, `unmatched`, `zeroPrice`, `ambiguousDate`, `futureDate`, `totalMismatch`, `possibleDuplicate`.

ML Kit's per-line confidence is nullable. Use it for `lowOcrConfidence` only when present.

### Dates
- Store the receipt date as a date without time.
- An all-numeric date that could be read two ways (for example 03/04/2026) is read month-first and flagged `ambiguousDate`.
- Stock movements are timestamped at confirmation time, not receipt date.

### Suppliers
- If a supplier table exists, let the user pick one on the review screen and store its ID. Always store the supplier name as text on the purchase.
- Do not build supplier management.

---

## 5. Phases

### Phase 0 — Discovery (no feature code)

1. Record the Flutter version, Dart SDK constraint and relevant `pubspec.yaml` entries.
2. Run `flutter analyze` and `flutter test` and record the results as the baseline.
3. Document, with file paths:
   - The Drift database, current schema version and how migrations are written and tested today.
   - Product model: ID, name, SKU or barcode, unit of measure, stock quantity, cost field and its type.
   - Stock movement model: fields, movement types, whether it can reference a source record.
   - Supplier model, if any.
   - **Whether sales store product cost at sale time.** If they do not, changing product cost will change past profit figures; report this prominently.
   - How money is stored today. If existing columns are not integer centavos, do not convert them; propose how new code converts at the boundary.
   - Existing image storage, backup or export features, and whether new tables and images would be covered.
   - Localization setup, shared UI components, theme tokens, error-handling pattern, test libraries.
   - The existing feature this one should be modeled on.
4. Check dependency compatibility for the packages in section 3.
5. Write `docs/receipt-scanning/SPEC.md` (this document) and `PROGRESS.md`.
6. Report findings, anything that conflicts with section 4, and a file-level plan for Phase 1.

**Stop.**

### Phase 1 — Persistence and the confirm transaction (no UI, no OCR)

This is the highest-risk part. It must be complete and tested before anything else exists.

**Schema.** Before changing any table, export the current schema so the migration can be tested from it (`dart run drift_dev make-migrations`, or the project's existing equivalent). Then make **all** schema changes for this feature in **one** version bump. Reuse existing tables where they exist; do not create parallel ones.

- **Purchases:** ID, scan session ID (UNIQUE), supplier ID (nullable), supplier name, receipt number (nullable), receipt date (nullable), printed subtotal, discount, tax and total (nullable), computed total, image path (nullable), notes, created timestamp.
- **Purchase items:** ID, purchase ID, product ID (nullable for skipped lines), description as printed, receipt quantity, pack size, stock quantity, line total, allocated adjustment, net line cost, purchase unit cost, skipped flag.
- **Receipt drafts:** as described in section 4.
- **Supplier product aliases:** normalized supplier name, normalized description, product ID, pack size, last-used timestamp; unique on (supplier, description).
- **Stock movements:** use the existing table. Each restock movement references its purchase. Add nullable reference columns only if there is no way to reference a source today.

**Domain.** Purchases are their own concept; receipt scanning is one way to create one. The confirm use case takes a validated purchase draft object and knows nothing about OCR, images or UI.

**Confirm use case, in one transaction:**
1. Return the existing purchase if the scan session ID was already confirmed.
2. Validate (blocking rules in section 4).
3. Insert purchase and purchase items.
4. Create requested new products.
5. For each non-skipped line, in order: read on-hand stock and current cost, add stock, update cost, insert a stock movement referencing the purchase.
6. Upsert aliases.
7. Mark the draft confirmed.

Any failure rolls back everything.

**Tests (in-memory database):**
- Migration from the previous schema version with seeded products, stock, movements and sales: all existing rows intact.
- Purchase and item creation; stock increment; one movement per non-skipped line; none for skipped lines.
- Pack size conversion (1 × 72 at ₱850.00 → +72 at 1181 centavos).
- Weighted average: normal case, on-hand zero, on-hand negative, two lines for the same product, rounding at the half-centavo.
- Discount allocation sums exactly to the discount.
- Rollback when a late step fails (nothing persisted, stock unchanged).
- Confirming the same scan session twice, sequentially and after a simulated failure between attempts: stock applied once.
- New product created inside the transaction and rolled back with it.
- Alias upsert.
- Past sale cost or profit values unchanged after a cost update.

**Stop.**

### Phase 2 — Capture, OCR and fixture export

1. Feature entry point "Scan Supplier Receipt" in the inventory or purchases area, following existing navigation conventions.
2. Tips screen → system camera or gallery → crop → preview → retake or continue. Draft row created first; lost-data recovery wired.
3. `ReceiptOcrService` behind an interface: takes an image path, returns a plain Dart `OcrResult` (blocks, lines, elements, each with text, bounding box, corner points, angle, nullable confidence, plus image dimensions). No ML Kit types leave this service.
4. Processing screen with loading, failure, empty-result and retry states. If OCR returns very little text or no monetary amounts, say the photo is unreadable and offer a retake. OCR failure must never crash the app.
5. **Debug builds only:** a "Save OCR dump" action that writes the `OcrResult` as JSON to the app's external files directory. Document the `adb pull` command.
6. `integration_test/receipt_ocr_test.dart`: runs the real recognizer on every image in `integration_test/fixtures/` and asserts non-empty output. If the folder is empty, the test skips with a clear message. Run it if a device or emulator is attached; otherwise report it as not run.
7. Widget tests for the capture flow and processing states, with the picker and OCR service faked through their interfaces.

At the end of this phase, tell me exactly how to record OCR dumps. **I will scan 5–10 real receipts and place the JSON files in `test/fixtures/receipts/` before Phase 3.**

**Stop.**

### Phase 3 — Parser

`ReceiptParserService` is pure Dart: `OcrResult` in, parsed receipt out. No Flutter, plugin or database imports.

**Do not assume OCR lines are receipt rows.** ML Kit commonly returns the description column and the amount column as separate blocks, and lines are not guaranteed to be in reading order. The pipeline is:

1. **Row reconstruction.** Group elements into rows by vertical overlap of their boxes, correcting for skew using line angle; sort each row left to right.
2. **Zoning.** Separate header (supplier, date, receipt number), item rows, and footer (subtotal, discount, VAT breakdown, total, payment). Payment lines such as CASH and CHANGE are ignored.
3. **Token classification** using horizontal position (right-aligned amount columns), patterns and neighbors — not regular expressions alone.
4. **Arithmetic resolution.** Use `quantity × unit price = line total` (±1 centavo) to decide which number is which when a row is ambiguous. A number inside a description (`1KG`, `155G`, `72s`) is not a quantity.
5. **Field provenance and reasons** per section 4.

**Layouts to support:**
- Description, quantity, unit price, line total on one row.
- Description and line total only (quantity and unit price *missing*, not guessed).
- Description on one row, then `24 @ 12.50   300.00` or `24 x 12.50   300.00` on the next.
- Amounts with `₱`, `P`, `PHP`, `Php`, thousands commas, whole numbers, and trailing single-letter tax flags.
- VAT breakdown lines (VATable sales, VAT amount, VAT-exempt, zero-rated) treated as informational.
- Dates in numeric and written-month forms.

**Digit normalization** (O→0, l→1, S→5, B→8 and similar) is applied only to tokens already classified as numeric by position, never to descriptions, and always adds `normalizedDigits`.

**Tests:**
- Golden tests over every file in `test/fixtures/receipts/`, with expected output reviewed by me.
- If that folder is empty, build synthetic `OcrResult` fixtures that include column-split blocks and out-of-order lines, and state in the report that the parser is **uncalibrated against real receipts**.
- Unit cases: currency symbols, commas, decimals, missing fields, discounts, VAT-inclusive breakdown, VAT added on top, inconsistent totals, two-line items, numbers inside descriptions, ambiguous and future dates, skewed input, empty input.

**Stop.**

### Phase 4 — Product matching

`ProductMatchingService` per section 4. Each result carries product ID (if any), method, candidates, and reasons.

Name normalization: case, punctuation, whitespace, unit spellings (`155G` vs `155 g`). Fuzzy comparison should be token-based so truncated POS descriptions can still surface the right candidate.

**Tests:** alias hit, alias with pack size, exact name, normalized name, fuzzy suggestion, no match, multiple candidates, below-threshold candidate not suggested, alias pointing at a deleted product.

**Stop.**

### Phase 5 — Drafts, review UI and confirmation

**Review screen** (loads by draft ID):
- Supplier, receipt number, receipt date, receipt image preview (tap to enlarge).
- Lines with description, matched product, receipt quantity, pack size, stock quantity, unit cost, line total and a status chip.
- Subtotal, discount, tax, printed total, computed total.
- Actions: edit line, add line, skip or unskip, remove, change product, create product.
- Every field is editable. Every edit is saved to the draft and marks the field as user-entered.

**Status chips:** Matched, Needs review, Unmatched, Manually corrected, Skipped. Tapping a chip shows the reasons in plain language.

**Line editor:** description, quantity, pack size, unit cost, line total, product selection with search, create product. Validate all inputs. Editing unit cost or quantity recalculates nothing silently; show the arithmetic and let the user pick which value to correct.

**Confirmation screen:** number of lines, total stock units added, purchase amount, matched products, new products, skipped lines, and all warnings. The action is labeled **Confirm Purchase and Update Inventory**. It is disabled while blocking issues exist and while a submission is in flight. On success, show the saved purchase; going back must not resubmit.

**UI rules:**
- Use existing theme tokens and shared components. Do not hard-code hex colors.
- Warning and danger colors are fills or icons with dark text, never text on white (insufficient contrast). Status is always icon plus label, never color alone.
- Follow the project's localization setup; do not hard-code strings if the app is localized.

**Tests:** review screen rendering from a draft, each chip state, line editing and validation, add, skip and remove, product selection and creation, confirmation enabled and disabled states, warnings listed, double-tap produces one purchase, resume after rebuilding the screen from the draft ID, error and retry states.

**Stop.**

### Phase 6 — Hardening and documentation

1. Walk every case below and confirm there is a handled path, a user-facing message that says what to do next, and a test where one is possible:
   camera unavailable or cancelled; permission denied; invalid or corrupt image; unreadable photo; empty OCR; missing quantity, unit price or line total; product not found; multiple candidates; invalid or negative inputs; total mismatch; duplicate receipt; database failure during confirm; app killed during capture, during review, and during confirmation; abandoned draft.
2. Confirm abandoned and confirmed drafts leave no orphan image files.
3. If the app has a backup or export feature, confirm the new tables and receipt images are covered, or report the gap.
4. Run `flutter analyze` and `flutter test` and compare against the Phase 0 baseline: no new analyzer issues, no previously passing test now failing.
5. Write feature documentation: setup, usage, architecture decisions, cost policy with a worked example, supported receipt layouts, OCR limits, model delivery and APK size impact, schema migration, commands.
6. Write `docs/receipt-scanning/MANUAL_QA.md`: a step-by-step device checklist covering everything in the "device-verified" list in section 9.

**Stop.**

---

## 6. Performance

- Nothing on the UI thread that scales with image size. Image work runs in a background isolate; OCR is asynchronous.
- At most one working copy of an image at a time besides the original capture.
- Visible progress for anything that takes longer than a moment.

---

## 7. Out of scope

Do not build these. Mention them in the documentation as known limits.

- Custom in-app camera screen.
- Handwritten receipts.
- One receipt spread across multiple photos.
- Voiding or reversing a confirmed purchase. Purchases are never deleted; a reversal flow is a later feature.
- Purchase history list and detail screens beyond the post-confirmation summary.
- Supplier management.
- iOS-specific setup and testing. Do not break the iOS build.
- Cloud sync, cloud OCR, analytics.
- Changes to sales, reports or any other existing feature.

---

## 8. Commands

Use the project's own scripts if they exist. Otherwise:

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter test integration_test   # requires an attached device or emulator
```

---

## 9. Acceptance

### Verified by you (must be run, with results reported)

1. Schema migration from the previous version preserves existing data.
2. Confirm transaction creates purchase, items, movements, stock and cost changes atomically, and rolls back fully on failure.
3. A scan session cannot apply stock twice.
4. Pack size, discount allocation and weighted average produce the documented results.
5. Past sale cost and profit values are unchanged by a cost update.
6. Parser golden tests pass on the fixtures in `test/fixtures/receipts/`.
7. Matching tests pass, including aliases.
8. Widget tests pass for capture states, processing states, review, editing, matching and confirmation.
9. `flutter analyze` shows no new issues and no baseline test regressed.
10. No `double` is used for money in the new code.

### Verified by me on a device (you provide the checklist, and never report these as done)

1. Capturing a receipt with the camera and importing one from the gallery.
2. Crop, rotate, preview and retake.
3. OCR on a fresh install in airplane mode.
4. Recovery after the app is killed during capture, review and confirmation.
5. End-to-end scan of real receipts with correct stock and cost afterward.
6. Readability of the review screen outdoors.

The feature is not complete while any real flow — capture, OCR, parsing, persistence, inventory update — is stubbed or mocked outside of tests.

---

## 10. Final delivery

After Phase 6, provide:

- Summary of what was implemented.
- Files created and modified.
- Dependencies added, with versions and reasons.
- The migration introduced.
- Decisions made beyond this spec.
- Test results, stated as actual command output.
- What remains unverified and what remains out of scope.
