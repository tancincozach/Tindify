# Business Rules and Invariants

Each invariant has an ID. Code that enforces an invariant references the ID in a comment. Each
invariant has at least one test that names the ID in its description, e.g.
`test('INV-03: sale rolls back entirely when stock deduction fails', ...)`.

"Enforced by" says where: **DB** = SQLite constraint or trigger, **Domain** = Dart service or
value object, **Txn** = the transaction boundary in a repository.

Formulas are in [financial-calculations.md](financial-calculations.md); this document states what
must always be true.

## Critical invariants

| ID | Invariant | Enforced by |
| --- | --- | --- |
| INV-01 | Money is integer centavos everywhere. No `double` touches a monetary value. | Domain (`Money`), code review |
| INV-02 | Stock quantities are integer base units. Unit conversion is multiplication by an integer factor. | Domain, DB types |
| INV-03 | Every multi-record business operation is atomic: it commits completely or not at all. | Txn |
| INV-04 | Every stock change has exactly one `inventory_movements` row, and `products.on_hand_base_qty = Σ qty_delta_base` and `products.inventory_value_centavos = Σ value_delta_centavos` for that product. | Txn, rebuild test |
| INV-05 | Ledger rows (inventory movements, customer ledger, cash movements, sales, sale items, payments, returns) are never updated or deleted. Corrections are new, compensating rows that reference what they correct. | Repository API (no update/delete methods), DB triggers that `RAISE(ABORT)` on UPDATE/DELETE |
| INV-06 | On-hand stock can't go below zero unless the owner has enabled `inventory.allow_negative_stock`. Even then, each oversold line is confirmed in the UI and recorded in `audit_events`. | Domain, Txn |
| INV-07 | A sale's totals are recomputed by the domain from database prices at checkout. Totals supplied by the UI are never persisted as-is. | Domain (`CheckoutService`) |
| INV-08 | For every sale: `Σ sale_items.net = sales.total = Σ payments.amount`, and `Σ sale_items.cost = sales.cost`. | Domain, Txn, test |
| INV-09 | A sale is recorded at most once. The sale id is generated when checkout begins and reused on retry; a second insert with the same id is a no-op that returns the existing sale. The checkout button is disabled while a submission is in flight. | DB (PK), Domain, UI |
| INV-10 | `sale_items.cost_centavos` is fixed at sale time from the cost pool. Changing a product's cost or later purchase prices never changes historical COGS or gross profit. | Txn, DB (append-only) |
| INV-11 | A customer's balance equals the sum of their ledger entries. `customers.balance_centavos` is a cache, never edited directly. | Txn, rebuild test |
| INV-12 | An unpaid credit (utang) sale is never recorded as cash received. Only `cash`-kind allocations create cash movements. | Domain |
| INV-13 | E-wallet (GCash, Maya) and other non-cash money is never part of drawer cash. | Domain |
| INV-14 | At most one cash session is open at a time. Closed sessions are immutable. | DB (partial unique index), Domain |
| INV-15 | Returned quantity per sale line never exceeds sold quantity, cumulatively across all returns. Refunds and cost reversals over a fully returned line sum exactly to the line's `net` and `cost`. | Domain, Txn, test |
| INV-16 | Discounts never make a line or a sale negative: `0 ≤ line_discount ≤ gross` and `0 ≤ order_discount ≤ subtotal`. | Domain, DB CHECK |
| INV-17 | Historical financial records are never deleted. Master data that has been referenced is archived, not deleted. | DB (RESTRICT FKs), repository API |
| INV-18 | Stored timestamps are UTC epoch milliseconds. Conversion to Asia/Manila happens only at presentation and at report-period boundaries. | Converter, Domain |
| INV-19 | Restoring a backup never silently replaces data: the user confirms, the current database is backed up first, and the incoming file is validated before the swap. | Backup service |
| INV-20 | Plain-text PINs are never stored or logged. | Security service, review |

## Products and units

- A product has exactly one **base unit** (`factor = 1`) and any number of additional units
  (pack = 20 sticks, ream = 200 sticks, kilogram = 1000 grams).
- The base unit is the smallest unit ever sold. A product with stock movements can't have its base
  unit changed, because that would reinterpret every historical quantity. Create a new product
  instead.
- A unit's `factor` can't be changed once the unit appears on a sale or purchase line. Archive it
  and add a new unit. Sale lines snapshot `unit_factor` regardless.
- Each unit has its own selling price. The price per base unit is **not** derived automatically,
  because a pack is often cheaper than 20 single sticks and the owner decides that.
- Units with `allows_fraction = false` (packs, pieces) sell only in whole numbers of that unit.
  Weight and volume units allow decimal entry, converted to whole base units. An entry that doesn't
  convert to a whole number of base units is rejected with a clear message.
- SKU and barcode are optional. When present, each is unique among non-archived products or units.
- Archiving a product hides it from the POS and search. It stays in history and reports.

## Inventory

- Movement types and their effect:

  | Type | Qty | Valued at |
  | --- | --- | --- |
  | `OPENING` | + | entered cost (or reference cost) |
  | `PURCHASE` | + | actual purchase line cost |
  | `SALE` | − | pool average (financial calculations §5) |
  | `SALE_RETURN` | + | the sale line's original cost share |
  | `ADJUSTMENT_IN` | + | pool average or reference cost |
  | `ADJUSTMENT_OUT`, `DAMAGED`, `EXPIRED` | − | pool average |
  | `REVERSAL` | opposite of the reversed movement | exact negation |

- Adjustments, damage, expiry and reversals require a reason.
- Only manual movements (`OPENING`, `ADJUSTMENT_*`, `DAMAGED`, `EXPIRED`) can be reversed directly.
  Sale and purchase movements are corrected through returns or new adjustments, never reversed on
  their own, so a sale and its stock can't drift apart.
- A stock count ("bilang") records the counted quantity and creates one `ADJUSTMENT_IN` or
  `ADJUSTMENT_OUT` for the difference.
- **Low stock**: `0 < on_hand ≤ threshold`, using the product's threshold or else the store
  default. **Out of stock**: `on_hand ≤ 0`. Alerts are computed by query, not stored.

## Point of sale

Checkout steps, all in one transaction (INV-03):

1. Validate the cart. It isn't empty, every product and unit exists and isn't archived, quantities
   are > 0 and valid for the unit, and discounts are within bounds.
2. Recompute prices and totals from the database (INV-07). If the total differs from the confirmed
   total, abort and show the updated cart.
3. Validate payments. Allocations sum to the total (INV-08), cash tendered ≥ cash allocation, credit
   requires a customer, and the credit limit check passes (below).
4. Check stock for each line (INV-06).
5. Insert `sales` with the pre-generated id (INV-09) and the next receipt number.
6. Insert `sale_items`, computing each line's cost from the pool and appending `SALE` movements.
7. Insert `payments`.
8. For a credit allocation, append a `CHARGE` to the customer ledger.
9. For a cash allocation, append a `SALE` cash movement to the open session, auto-opening one if
   none is open.

**Credit limit**: if `balance + credit_allocation > credit_limit`, checkout is blocked unless the
owner explicitly overrides. An override writes an `audit_events` row.

**Split payments**: any combination of methods, with at most one `credit` allocation and at most
one cash allocation.

## Customers and utang

- Balance-forward ledger: collections reduce the overall balance and aren't matched to specific
  sales ([ADR-0005](decisions/0005-balance-forward-customer-ledger.md)).
- A collection must be > 0 and ≤ the current balance.
- `ADJUSTMENT` entries need a reason and are listed distinctly in the customer's ledger view.
- A customer with a non-zero balance can't be archived.
- Purchase history is the customer's sales. Collection history is their `PAYMENT` ledger entries.

## Returns

- A return references the original sale, found by receipt number or from the recent list.
- For each line, the owner chooses **Restock** (back to shelf) or **Discard** (damaged or expired).
- The refund first reduces the customer's utang, by up to the smaller of the sale's credit portion
  and the customer's current balance. Any remainder is refunded by the chosen method.
- Voiding a whole sale means returning every line. There is no separate void operation.

## Expenses

- Expenses can't be paid with `credit`.
- Expenses aren't edited. A wrong expense is voided (with a reason) and entered again. Voiding a
  cash expense appends an `EXPENSE_VOID` cash movement to the **current** open session, not the
  original one, because closed sessions are immutable (INV-14).
- Stock purchases are **not** expenses (financial calculations §7).

## Cash drawer

- The opening cash entered at onboarding opens the first session.
- When a cash movement is needed and no session is open, one opens automatically. Its
  `opening_cash` is the previous session's counted cash (or 0), and the owner is told that a
  session was opened.
- Closing: the owner counts the cash, and the app stores expected, counted and discrepancy. A
  closed session can't be reopened.
- Withdrawals (owner drawings) and adjustments require a note.

## Settings

| Key | Default | Notes |
| --- | --- | --- |
| `inventory.allow_negative_stock` | `false` | INV-06 |
| `pos.allow_order_discount` | `true` | |
| `security.pin_enabled` | `false` | the PIN hash lives in secure storage, never here |

The default low-stock threshold lives on `stores.default_low_stock_base_qty`.
Every settings change writes an `audit_events` row.

## Security (v1)

- Optional 4–6 digit PIN, hashed with PBKDF2-HMAC-SHA256 (≥ 100,000 iterations, 16-byte random
  salt) and stored in Flutter Secure Storage. When the PIN is enabled, destructive actions need
  it: restore, archiving records with history, the negative-stock toggle, and cash adjustments.
- **Known limitation:** the SQLite database is **not encrypted** at rest in v1. It relies on the
  Android app sandbox. A backup exported outside the app can be read by anyone who obtains the
  file, and the export screen says so plainly. The app makes no claim of encryption.
- Before a restore, the backup file is validated: format version, checksum,
  `PRAGMA integrity_check`, `PRAGMA foreign_key_check`, and a schema version no newer than the app's.
- Input is validated at domain boundaries: names are trimmed and length-limited, amounts and
  quantities are bounded, and SQL is never built from strings.
