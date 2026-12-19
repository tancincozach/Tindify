# Development Roadmap

Work proceeds in phases. Each phase is one or more feature branches and pull requests into `main`.
A phase is done only when `dart format --set-exit-if-changed .`, `flutter analyze` (zero issues)
and `flutter test` all pass and the documentation is updated.

Branches: `feature/<name>`, `fix/<name>`, `docs/<name>`. Commits: Conventional Commits, e.g.
`feat(pos): implement sales checkout`.

### Implementation status (2026-12-19)

Implemented on `develop`:

- Environment: Flutter 3.50.3 / Dart 3.14.3 and JDK 17; Android debug APK builds.
- Product edit, category management, customer edit, POS per-line discounts, order-discount
  setting enforcement, closed cash-session history, cache rebuild routines for products and
  customers, supplier management/linking, expense-category management, custom unit management,
  dashboard best-seller chart, in-app cache rebuild, rotating release log files, receipt
  sharing, barcode entry/search and a security review are implemented.
- Phase 1–6 features: money/IDs/Manila time, full v1 Drift schema (seeds, indexes,
  append-only and cash-session triggers), onboarding, products/categories/units, inventory
  (restock, adjust, count, reverse), POS checkout, sales history and returns, customers/utang
  ledger and collections, expenses/void, cash sessions/closing, dashboard, reports and
  localization (English).
- Phase 7: versioned backup/restore (restore applies on next launch after validation and a
  pre-restore backup, keeping the last 5 automatic backups), CSV export, optional PBKDF2 PIN
  with lock screen and PIN-gated destructive actions, release signing configuration (keystore
  kept out of git), release notes, full-flow service test with restart persistence, and
  performance tests for 2,000 products and 12 months of reports.
- Verification: `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test`
  (85 tests) and on-device `integration_test/app_test.dart` (cash sale + utang/collection flows) on an
  Android emulator pass;
  drift schema v1 exported.

Not done yet: final AAB/APK signing with the owner's keystore.

## Phase 0 — Architecture and technical design ✅

- [x] Repository and environment review (below)
- [x] [architecture.md](architecture.md)
- [x] [database-schema.md](database-schema.md) with ERD, transaction boundaries and migration strategy
- [x] [business-rules.md](business-rules.md) with invariants INV-01…INV-20
- [x] [financial-calculations.md](financial-calculations.md)
- [x] [decisions/](decisions/) ADR-0001…0007

### Environment findings (2026-12-19)

| Item | State | Needed for |
| --- | --- | --- |
| Repository | Empty, no commits on `main` | — |
| Flutter SDK | **Not installed** | Phase 1 onward |
| JDK | **Not installed** (no `java` on PATH) | Android builds (`flutter build apk`), not for `analyze`/`test` |
| Android SDK | Installed: platforms 36, 37; build-tools 36, 37; platform-tools; emulator | Android builds, emulator runs |

Before Phase 1: install the Flutter stable SDK and a JDK 17+ (or point Flutter at Android
Studio's bundled JBR), then run `flutter doctor --android-licenses` and `flutter doctor`.

## Phase 1 — Project foundation

Small, verifiable tasks, in order. Each task ends green (format, analyze, test).

| # | Task | Done when |
| --- | --- | --- |
| 1.1 | `flutter create --platforms android,ios --project-name tindify .` with the chosen org id; strip the counter demo; `analysis_options.yaml` with `flutter_lints` plus `strict-casts`, `strict-raw-types`, `strict-inference` | App builds; analyze is clean |
| 1.2 | `core/money`: `Money`, `roundHalfAwayFromZero`, `allocateLargestRemainder`, peso input parsing and formatting | Unit tests cover rounding of negatives and halves, allocation sums, parsing (`"1,234.5"`, `"0.05"`, invalid input) |
| 1.3 | `core/ids` (UUIDv7 `IdGenerator`) and `core/time` (`Clock`, Manila day/week/month → UTC bounds) | Unit tests with fixed clocks, including period boundaries just around Manila midnight |
| 1.4 | Drift setup: `AppDatabase`, UTC-millis converter, `beforeOpen` (`foreign_keys = ON`, WAL, `foreign_key_check` in debug). Schema v1 with the foundation tables `stores`, `app_settings`, `units`, `payment_methods`, `expense_categories`, `cash_sessions`, `cash_movements`, `document_sequences`, `audit_events` and `schema_migrations`, plus seed data | DB tests on `NativeDatabase.memory()`: seeds present, FKs enforced, CHECK constraints reject bad enums, second open session rejected (INV-14); `drift_schemas/drift_schema_v1.json` exported |
| 1.5 | Error types (`core/errors`) and logging setup | Unit tests for `SqliteException` → domain exception mapping |
| 1.6 | Riverpod `ProviderScope` bootstrap; providers for database, clock and id generator | Widget smoke test with overridden providers |
| 1.7 | Theme (architecture.md colors, Material 3, tabular figures) and localization scaffolding (ARB, `en`) | Widget test renders the themed app; no hard-coded user-facing strings outside ARB |
| 1.8 | GoRouter with onboarding redirect and bottom-navigation shell (placeholder screens) | Widget tests: no store → `/onboarding`; store exists → `/` |
| 1.9 | Onboarding: store name, owner name, address, opening cash, default low-stock threshold. One transaction writes `stores`, settings and the first `cash_sessions` row | DB test: atomic; widget test: validation messages; data survives reopening the database |
| 1.10 | CI: GitHub Actions running the format check, `build_runner`, analyze and test | Workflow green on the PR |

**Schema rule while unreleased:** until the first release, schema v1 may be edited in place. From
the first release onward, every change is a new version with a migration and a migration test.

## Phase 2 — Products and inventory

Tables: `categories`, `products`, `product_units`, `inventory_movements`, `suppliers`,
`stock_purchases`, `stock_purchase_items`.

- Category CRUD and archive.
- Product create/edit/archive/search with base unit and extra units (factor, price, barcode,
  allows_fraction), and opening stock with cost.
- Cost pool calculator (pure) with exhaustive unit tests: averages, emptying to zero, oversell,
  restock into negative stock.
- Stock movements: restock (purchase), adjust, damaged, expired, count, reversal.
- Append-only triggers on `inventory_movements`; cache rebuild query and test (INV-04, INV-05).
- Low-stock and out-of-stock lists.

## Phase 3 — POS and sales

Tables: `sales`, `sale_items`, `payments`, `sale_returns`, `sale_return_items`.

- Cart (pure, Freezed) with unit selection, quantity, line and order discounts.
- `CheckoutService`: recompute, validate, idempotent id, atomic write (INV-03, 07, 08, 09, 12).
- Payment sheet: cash with change, GCash, other methods, split payments.
- Sales history, receipt view.
- Returns with restock or discard (INV-15).
- Tests: rollback when any step fails, duplicate submission, oversell on and off, price changed
  during checkout.

## Phase 4 — Customers and credit (utang)

Tables: `customers`, `customer_ledger`.

- Customer CRUD and archive (blocked while balance ≠ 0).
- Credit sales from the POS, credit-limit check and override audit.
- Collect payment (bayad), partial and full; adjustments with reason; opening balances.
- Ledger statement view; balance rebuild test (INV-11).
- Returns against utang.

## Phase 5 — Expenses and cash management

Tables: `expenses`.

- Expense entry, and void with reason.
- Cash drawer screen: current session, movements, cash in/withdrawal/adjustment, close with count.
- Daily closing summary.

## Phase 6 — Dashboard and reporting

- Report queries implementing financial-calculations §7. Each has a database test built on a fixed
  scenario whose expected figures are worked out by hand in the test.
- Dashboard: today's sales, transactions, net sales, gross profit, expenses, estimated net profit,
  cash collected, receivables, low stock, best sellers. Day/week/month filter.
- Inventory valuation and product performance.

## Phase 7 — Backup, reliability and release

- Backup/restore per ADR-0007, and CSV export.
- Optional PIN (PBKDF2, secure storage), lock screen, PIN-gated destructive actions.
- Integration tests: full sale, credit sale + collection, restock, return, daily close, restart
  persistence, airplane-mode run.
- Performance pass: POS search with 2,000+ products, reports over 12 months of data.
- Security review against business-rules "Security (v1)".
- Release build (AAB/APK), signing setup (keystore kept out of git), release notes.

---

## Handoff to the implementation agent (opencode)

Phase 0 is documentation only. Implementation from Phase 1 onward is handed to opencode. Ground
rules for that work:

1. **These docs are the spec.** If an implementation detail needs to differ, update the relevant
   doc (or add an ADR) in the same pull request and say why. Don't drift silently.
2. **Start with the environment.** Flutter and a JDK aren't installed on the development machine
   (see Environment findings). Install them before task 1.1, and record the versions in the PR
   description.
3. **One task, one commit, green each time.** Follow the Phase 1 table in order, and don't scaffold
   later-phase features early.
4. **Money and stock code is pure Dart and is tested first** (`core/money`, cost pool, cart math),
   before any screen uses it.
5. **Never mock the database** in tests that check constraints, transactions or migrations. Use
   `NativeDatabase.memory()`.
6. **Name invariants in tests** (`INV-xx`) so coverage of business-rules.md is traceable.
7. **Git:** feature branches off `main`, Conventional Commits, PRs into `main`. The repository has
   no commits yet. The first commit should add `docs/`, `README.md` and `.gitignore`.
