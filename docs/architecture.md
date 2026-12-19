# Architecture

## Goals that shape the design

1. **Offline-only, single device.** No network code, accounts or servers in v1. SQLite is the
   source of truth.
2. **Correct money and stock.** Atomic, auditable, integer-based ([business-rules](business-rules.md)).
3. **Simple for the owner, simple for the next developer.** Add a layer only when it removes a real
   problem.
4. **Sync-ready, not sync-built.** Data shapes allow a future sync to be added without rewriting
   history ([ADR-0002](decisions/0002-uuidv7-identifiers.md)).

## Stack

| Concern | Choice | Why |
| --- | --- | --- |
| UI | Flutter (stable), Material 3, custom theme | Android-first, one codebase for future tablet/iOS |
| State + DI | Riverpod (code-generated providers) | Compile-safe DI, easy overrides in tests, no `BuildContext` needed in services |
| Navigation | GoRouter | Declarative routes, redirect for onboarding/PIN gate |
| Database | Drift on SQLite | Typed queries, transactions, stream queries for reactive UI, schema export and migration tests |
| Immutable models | Freezed, only for domain types with value semantics (cart, checkout request, report rows) | Avoid hand-written `==`/`copyWith`; not used for Drift row classes, which Drift already generates |
| Formatting | `intl` | `₱` currency formatting and Manila dates |
| IDs | `uuid` (v7) | See ADR-0002 |
| Preferences | SharedPreferences | Non-sensitive UI preferences only |
| Secrets | Flutter Secure Storage | PIN hash and salt |
| Charts | fl_chart | Dashboard only, sparingly |
| Files | file_picker, path_provider, csv, archive | Backup, restore and export |
| Crypto | `cryptography` (PBKDF2) | PIN hashing |
| Tests | flutter_test, mocktail, integration_test; Drift `NativeDatabase.memory()` | Real SQLite in DB tests (never mocked) |

Each dependency is added in the phase that first uses it, not up front.
See [ADR-0001](decisions/0001-flutter-riverpod-drift.md).

## Layers

```
presentation  →  application/domain  →  data
 (widgets,        (services, policies,    (Drift tables, DAOs,
  notifiers)       pure calculations)      repository impls)
```

| Layer | Contains | May depend on | Must not |
| --- | --- | --- | --- |
| Presentation | Screens, widgets, Riverpod notifiers, UI state | domain | run SQL, compute money, hold business rules |
| Domain / application | Value objects (`Money`), pure calculators (cart totals, cost pool, allocation), services that orchestrate a use case (`CheckoutService`), repository interfaces where a test seam is needed | core utilities | import Flutter widgets or Drift |
| Data | Drift tables, DAOs, repository implementations, transactions | domain types, Drift | contain business formulas (they call domain calculators) |

Pragmatic rules:

- **Repository interfaces only where they pay off.** Services that need a test seam (checkout,
  returns, backup) depend on an interface. Simple read-only lists may read a DAO directly through a
  provider. Both are tested against a real in-memory database.
- **Use-case services, not use-case-per-class ceremony.** One `CheckoutService` with `checkout()`,
  not `CompleteSaleUseCase`, `ValidateCartUseCase`, and so on.
- **Transactions live in the data layer.** The service calls one repository method per business
  operation (e.g. `salesRepository.recordSale(command)`), and that method owns the whole atomic
  write.
- **Pure functions for money.** Every financial formula is a pure Dart function, unit-tested without
  Flutter or a database.

## Folder structure

```
lib/
  main.dart                      # bootstrap: open DB, ProviderScope, runApp
  app/
    app.dart                     # MaterialApp.router
    router/                      # GoRouter config, route names, redirects
    theme/                       # ColorScheme, typography, component themes
    localization/                # ARB files (en; fil later)
  core/
    database/
      app_database.dart          # @DriftDatabase, migrations, beforeOpen pragmas
      tables/                    # one file per table group
      daos/
      converters/                # UTC millis DateTime converter, enum converters
      migrations/                # step functions per version
    money/                       # Money, rounding, allocation
    errors/                      # AppException hierarchy
    ids/                         # UUIDv7 generator (injectable for tests)
    time/                        # Clock (injectable), Manila period helpers
    logging/
    widgets/                     # app-wide building blocks (AmountField, ConfirmDialog…)
  features/
    onboarding/
    dashboard/
    products/                    # includes categories and units
    inventory/
    pos/
    sales/                       # history, receipt, returns
    customers/                   # includes utang ledger and collections
    expenses/
    cash/                        # sessions, movements, closing
    reports/
    backup/
    settings/
  shared/
    extensions/
    formatters/
test/
  unit/                          # pure domain tests
  database/                      # real in-memory SQLite: constraints, txns, migrations
  widget/
  helpers/                       # test DB factory, fixtures, fake clock/ids
integration_test/
drift_schemas/                   # exported schema JSON per version
docs/
```

Each feature folder contains only the sub-folders it needs, chosen from `presentation/`,
`domain/` and `data/`. Empty layers aren't created.

Compared with the original brief, `categories` lives in `products`, `credit` in `customers` and
`cash_management` is named `cash`. Each of those pieces is too small to stand alone. A
`test/database/` folder is split out from unit tests so that "never mock the database" is easy to
see and enforce.

## State management conventions

- Read models are Drift **stream queries** exposed through `StreamProvider`s, so screens update
  automatically after any write.
- Commands (checkout, restock, collect payment) go through a notifier or `AsyncNotifier` that
  calls a service and exposes `AsyncValue` for loading and error states.
- Providers are small and feature-scoped. No global "app state" provider.
- `Clock` and `IdGenerator` are providers, overridden in tests for determinism.

## Error handling

- Domain errors are typed: `ValidationException` (the user can fix it), `BusinessRuleException`
  with an invariant code (e.g. `INV-06` insufficient stock), `ConflictException` (prices changed
  during checkout), `StorageException` (unexpected database or file failure).
- Repositories translate `SqliteException` constraint failures into these types. Nothing
  swallows an exception. Unexpected errors are logged and shown as a generic, non-technical message
  with the option to retry.
- User-facing messages are localized strings, never raw exception text.

## Logging

`package:logging` with a single root listener. Debug builds print to the console. Release builds
keep a small rotating log file in app storage for support. PINs and customer contact details are
never logged.

## Navigation map (v1)

```
/onboarding                     (redirect target until a store exists)
/lock                           (redirect target when PIN enabled and locked)
/                               dashboard (Kita)
/pos                            POS (Benta)  ← primary action, one tap from anywhere
/sales, /sales/:id              history, receipt, return
/products, /products/:id        Produkto
/inventory                      Imbentaryo: stock list, movements, restock, adjust
/customers, /customers/:id      Utang: ledger, collect payment (Bayad)
/expenses                       Gastos
/cash                           drawer session, closing
/reports
/settings, /settings/backup
```

Bottom navigation: **Benta · Produkto · Utang · Kita · More**.

## Localization

English first, with every user-facing string in ARB files from day one. Filipino is then a
translation, not a refactor. The business terms (Benta, Utang, Bayad, Gastos, Kita, Produkto,
Imbentaryo) are the navigation labels in both locales.

## Theme

| Token | Value |
| --- | --- |
| Primary | `#16834A` forest green |
| Secondary | `#65B96E` |
| Background | `#F8FAF8` |
| Min touch target | 48 dp (POS product tiles larger) |
| Money text | tabular figures so amounts align |

Text on the primary and secondary colors is checked for WCAG AA contrast. POS amounts are large and
high-contrast.

## Future sync readiness (not implemented)

What v1 already does so sync can be added later:

- UUIDv7 primary keys generated on the device, so ids can't collide across devices.
- UTC timestamps, plus `created_at` and `updated_at` on mutable master data.
- Append-only ledgers, so a sync can merge events instead of resolving conflicts on balances.
- Cached balances that can be rebuilt from ledgers after a merge.

What v1 deliberately does **not** do: device ids, a change-tracking table, tombstones, a server
schema. Those get designed when sync is a real requirement.

## Backup

See [ADR-0007](decisions/0007-backup-format.md).
