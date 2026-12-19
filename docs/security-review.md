# Security review (v1)

Review of Tindify 1.0.0 against the "Security (v1)" section of
[business-rules.md](business-rules.md).

## Controls in place

| Area | Control | Evidence |
| --- | --- | --- |
| PIN storage | Optional 4–6 digit PIN hashed with PBKDF2-HMAC-SHA256, 100,000 iterations, random 16-byte salt, stored in Flutter Secure Storage. Plain-text PIN is never stored or logged. | `security_service.dart`, `backup_security_test.dart` (INV-20) |
| PIN gating | Restore, archiving products/customers/categories/suppliers, negative-stock toggle and cash adjustments require PIN when enabled. Lock screen on launch. | `pin_gate.dart`, `lock_screen.dart`, settings/archive/cash screens |
| Backup validation | Format, format version, schema version, SHA-256 checksum, `integrity_check` and `foreign_key_check` before accepting a restore. | `backup_service.dart`, backup tests |
| Restore safety | Current database is backed up first, then the validated database is staged and swapped at next launch. | `stageRestore`, `applyPendingRestore`, tests (INV-19) |
| Input validation | Domain validation trims and bounds names/amounts/quantities; SQL uses Drift queries/parameters, never string-built SQL. | Services, `app_exception.dart` |
| Local-only data | No network code, accounts or servers; SQLite is the only source of truth. | Architecture, dependencies |
| Logging | Logs contain operational messages; PINs and customer contact details are never logged. Release logs rotate in app storage. | `logging.dart`, `rotating_log_file.dart` |

## Known limitations (documented)

- The SQLite database is **not encrypted at rest**; it relies on the Android/iOS app sandbox.
- Backup exports (`.tindify-backup`) and CSV exports contain customer names and utang balances in
  plain form. The export screen warns the owner to keep files private.
- A lost PIN cannot be recovered; clearing app data removes the PIN and the database.
- Device screen lock/biometric binding is not implemented; the PIN is app-level only.

## Recommendations for post-1.0

- Add optional biometric unlock and rate limiting after repeated wrong PIN attempts.
- Consider encrypted backups with an explicit key-recovery trade-off (ADR-0007 deferred this).
- Add release-build obfuscation and screenshot protection for sensitive ledger screens if needed.
