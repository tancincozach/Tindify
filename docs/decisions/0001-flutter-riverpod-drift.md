# ADR-0001: Flutter, Riverpod and Drift

- Status: Accepted
- Date: 2026-12-19

## Context

Tindify is an Android-first, offline-only app whose core is a relational, transactional data model
(sales, stock ledger, credit ledger, cash ledger). It must be testable without a device, and may
later target tablets and iOS.

## Decision

- **Flutter + Material 3** for the UI.
- **Riverpod** (with code generation) for state and dependency injection.
- **Drift** over SQLite for persistence.
- **GoRouter** for navigation.

## Alternatives considered

| Option | Rejected because |
| --- | --- |
| Bloc | More boilerplate per feature, and DI still needs a separate solution. Riverpod gives both, with test overrides. |
| Provider / GetIt | Runtime lookup errors; weaker test isolation. |
| sqflite (raw) | No typed queries, no schema export or migration test tooling, more hand-written mapping. |
| Isar / Hive / ObjectBox | Not relational. Ledgers, foreign keys and multi-table transactions are the heart of this app. |
| Floor | Less active; weaker migration testing than Drift. |

## Consequences

- `build_runner` code generation is part of the workflow (Drift, Riverpod, Freezed).
- Database tests run on the host with `NativeDatabase.memory()` and need the SQLite library
  available on the test machine (and in CI).
- Drift stream queries make screens reactive without manual refresh logic.
