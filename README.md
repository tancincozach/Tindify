# Tindify

**Your Store. Smarter.**

Tindify is an offline-first Android app that helps Filipino sari-sari store owners and small
neighborhood retailers run their store: sales (benta), products (produkto), inventory
(imbentaryo), customer credit (utang), payments (bayad), expenses (gastos) and earnings (kita).

Everything runs on the phone. There is no account, no server and no internet requirement;
a local SQLite database is the source of truth.

## Status

Pre-release. Core store, POS, utang, cash, reports, backup/restore and PIN features are
implemented on `develop`; release signing and on-device integration tests remain. See
[docs/development-roadmap.md](docs/development-roadmap.md).

## Documentation

| Document | Purpose |
| --- | --- |
| [Architecture](docs/architecture.md) | Layers, folders, state management, boundaries |
| [Database schema](docs/database-schema.md) | ERD, tables, constraints, migrations |
| [Business rules](docs/business-rules.md) | Invariants every feature must preserve |
| [Financial calculations](docs/financial-calculations.md) | Money, rounding, cost, profit, cash, receivables |
| [Roadmap](docs/development-roadmap.md) | Phases and task breakdown |
| [Decisions](docs/decisions/) | Architecture decision records |

## Development

Requires the Flutter stable SDK. Once the app is scaffolded (Phase 1):

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart format .
flutter analyze
flutter test
```
