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

## Amendment: format version 2 (2026-12-21)

Receipt scanning stores one kept photo per confirmed purchase outside SQLite, so a database-only backup lost them. Format version 2 adds those photos:

```
manifest.json
tindify.sqlite
receipt_images/purchases/<scan id>.jpg   (one per purchase that has a photo)
```

- `manifest.json` gains `"images": [{"path": "purchases/<id>.jpg", "sha256": "…"}]`.
- Only paths referenced by `stock_purchases.image_path` in the snapshot are included. A referenced file that is missing on disk is skipped, and that purchase simply has no photo. Working photos of unfinished scans are not backed up.
- **Restore** verifies each image's SHA-256 and rejects any path that is not `purchases/<id>.jpg`, which prevents writing outside the image folder.
  - Images are staged in `receipt_images.pending-restore/` *before* the database is staged.
  - On the next start, the staged folder replaces `receipt_images/`. The old folder is kept once as `receipt_images.pre-restore/`. Then the database is swapped.
  - A crash between the two steps is completed on the following start.
- **Version 1 backups are still accepted.** Restoring one leaves the current images untouched.
- **Limitation:** photos are held in memory while the ZIP is built, like the database snapshot. Each is at most about 2000 px JPEG q85.
- **CSV export** now also writes `purchases.csv` and `purchase_items.csv`.
