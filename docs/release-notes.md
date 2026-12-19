# Release notes

## 1.0.0 (unreleased)

Tindify is an offline-first sari-sari store app. Everything runs on the phone with a local
SQLite database; no account, server or internet connection is required.

### Features

- Onboarding with store details, opening cash and default low-stock threshold.
- Products with categories, base and extra units, prices, barcodes, opening stock and cost.
- Inventory: restock purchases, adjustments, damage/expiry, stock counts, reversals, low-stock
  and out-of-stock alerts, and movement history.
- POS (Benta): search, cart, line/order discounts, fractional units, split payments (cash,
  GCash, other methods, utang), cash tendered/change, oversell and credit-limit confirmations.
- Sales history, receipts (shareable as text) and returns with restock or discard, refunds to cash or utang.
- Barcode values on product units searchable in POS.
- Customers (Utang): balance-forward ledger, credit limits, collections (bayad), adjustments,
  opening balances and archive protection.
- Expenses (Gastos): record and void with reasons.
- Cash drawer: automatic session opening, cash in, withdrawals, adjustments, expected cash and
  closing over/short.
- Dashboard (Kita) and reports: sales, discounts, returns, COGS, gross profit, expenses,
  inventory losses, estimated net profit, cash collected, receivables, inventory value and best
  sellers for day/week/month.
- Backup and restore (`.tindify-backup` ZIP with manifest, checksum and validation), CSV export,
  and optional 4–6 digit PIN with lock screen and PIN-gated destructive actions.
- English localization scaffolding (ARB) with Filipino business terms in navigation.

### Known limitations

- The SQLite database and exported backups are **not encrypted**. Backups contain customer
  names and utang balances in plain form; keep backup files private.
- Restore validates the file, backs up current data first, and applies the restored database on
  the next app launch.
- Release signing keystore is not committed; provide `android/key.properties` to sign a release
  build.

### Verification

- `dart format --set-exit-if-changed .`
- `flutter analyze`
- `flutter test` (85 tests)
- `flutter build apk --debug`
- `flutter build apk --release` and `flutter build appbundle --release` (fall back to debug signing until `android/key.properties` is supplied)
- `flutter test integration_test/app_test.dart -d <android-device>` (on-device onboarding → product → sale → dashboard flow)

## Release signing setup

The keystore and `android/key.properties` are never committed (both are in `.gitignore`).

```sh
keytool -genkeypair -v -keystore ~/tindify-release.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias tindify
```

Create `android/key.properties`:

```properties
storePassword=your-store-password
keyPassword=your-key-password
keyAlias=tindify
storeFile=/absolute/path/to/tindify-release.jks
```

Then build `flutter build appbundle --release` (or `flutter build apk --release`).
