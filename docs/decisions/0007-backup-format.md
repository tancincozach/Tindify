# ADR-0007: Versioned backup file format

- Status: Accepted
- Date: 2026-12-19

## Context

Phones get lost, broken or replaced. The database is the only copy of the store's records, so a
backup must be complete, verifiable and restorable onto a newer app version. A bad restore must
never destroy good data (INV-19).

## Decision

A backup is a single `.tindify-backup` file: a ZIP containing

```
manifest.json
tindify.sqlite
```

`manifest.json` (example values):

```json
{
  "format": "tindify-backup",
  "format_version": 1,
  "schema_version": 1,
  "app_version": "1.0.0",
  "created_at": "2026-12-19T10:15:00.000Z",
  "store_name": "Sample Store",
  "db_sha256": "…"
}
```

- **Create**: `VACUUM INTO` a temporary file to get a consistent snapshot of the open database,
  hash it, zip it with the manifest, then save it through the system file picker (Storage Access
  Framework). No broad storage permission is needed.
- **Restore**: pick a file → check `format` and `format_version` → verify the SHA-256 → open the
  extracted database read-only and run `PRAGMA integrity_check` and `PRAGMA foreign_key_check` →
  reject if `schema_version` is newer than the app → show the store name and date and ask for
  confirmation (and the PIN if enabled) → automatically back up the current database into app
  storage → close, swap files, reopen (Drift migrates older schemas forward) → write an
  `audit_events` row. If any step fails, the original database stays in place.
- **CSV export** (sales, items, products, customers with balances, expenses) is a separate,
  human-readable export, not a restore format.

## Alternatives considered

| Option | Rejected because |
| --- | --- |
| Raw `.sqlite` copy | No metadata, no integrity check, so the app can't tell what it's restoring. |
| JSON export of all rows | Slow, large, and must be kept in sync with every schema change. SQLite is already a portable format. |
| Encrypted backup | Desirable, but key management (lost PIN = lost backup) needs its own design. Deferred, and documented as a limitation. |

## Consequences

- Backups contain customer names and utang balances **in plain form**. The export screen warns the
  owner to keep the file private.
- The last few automatic pre-restore and pre-migration backups are kept in app storage and pruned.
