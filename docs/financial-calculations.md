# Financial Calculations

This document is normative. Reports, the POS and every repository must compute money exactly as
described here. If code and this document disagree, the code is wrong until this document is
changed in a reviewed pull request.

All formulas are implemented once, in pure Dart under `lib/core/money/` and
`lib/features/*/domain/`, with unit tests. Widgets and SQL never re-derive them.

---

## 1. Representation

### 1.1 Money

- Money is an `int` number of **centavos** (PHP minor unit). `₱100.50` → `10050`.
- Persisted as SQLite `INTEGER`. Dart `int` is 64-bit on Android, so overflow is not a practical
  concern (≈ ₱92 quadrillion).
- `double` is **never** used for money: not in storage, not in arithmetic, not in parsing.
  User input `"100.5"` is parsed by string splitting into pesos and centavos, not `double.parse`.
- Wrapped in a `Money` value type (`lib/core/money/money.dart`) that exposes `+`, `-`,
  comparison, `isNegative`, `allocate(...)` and `multiplyRatio(num, den)`, and formats via `intl`
  as `₱1,234.50`.

### 1.2 Quantity

- Stock is tracked per product in an integer number of **base units** (`base_qty`).
- The base unit is the smallest unit the store ever sells: *stick* for cigarettes, *piece* for
  candy, *gram* for rice sold by weight, *millilitre* for cooking oil sold by volume.
- A product unit (pack, ream, kilo, bottle…) has an integer `factor` = number of base units it
  contains. Converting is integer multiplication; it never produces fractions.
- A displayed quantity in a sale unit is `base_qty / factor`, rendered as a decimal for display
  only (`250 g` sold in `kg` shows as `0.25 kg`).

See [ADR-0003](decisions/0003-integer-money-and-quantities.md).

### 1.3 Rates and ratios

Costs per base unit are frequently fractional centavos (₱45.00/kg = 4.5 centavos/gram). They are
never stored as a per-unit decimal. They are stored as an exact ratio
`(amount_centavos, per_base_qty)` and only rounded at the moment a concrete amount is produced.

---

## 2. Rounding

One rule, used everywhere a ratio produces centavos:

> **Round half away from zero to the nearest centavo** (`roundHalfAwayFromZero(n, d)`), computed
> with integer arithmetic: `q = (2·|n| + d) ~/ (2·d)`, then reapply the sign.

Where a total must be split into parts (discount allocation, partial returns), use the
**largest-remainder method** so the parts always sum exactly to the total. A rounding difference is
never left unassigned and never "lost".

Rounding happens:

| Where | Rounded value |
| --- | --- |
| Line price for fractional units | `unit_price × base_qty / factor` |
| Percentage discounts | converted to a centavo amount once, at entry |
| Transaction discount allocation | allocated across lines by largest remainder |
| Cost of goods sold | per sale line, from the cost pool ratio |
| Partial returns | refund and cost reversal, by ratio of the original line |

Totals are always **sums of already-rounded line amounts**, never re-rounded.

---

## 3. Sale line math

For each cart line:

```
gross            = round(unit_price × base_qty / factor)        // = unit_price × units when whole
line_discount    = entered amount (0 ≤ line_discount ≤ gross)
after_line       = gross − line_discount
```

For the sale:

```
gross_sales_total     = Σ gross
line_discounts_total  = Σ line_discount
subtotal              = Σ after_line
order_discount        = entered amount (0 ≤ order_discount ≤ subtotal)
total                 = subtotal − order_discount                    // amount due
```

`order_discount` is allocated to lines in proportion to `after_line`, largest remainder,
producing `order_discount_alloc` per line, so that:

```
net (per line)   = after_line − order_discount_alloc
Σ net            = total                                             // invariant
```

`net` per line is persisted. It is what a return refunds against, and it lets per-product reports
include the order discount without re-deriving it.

**The domain recomputes all of this at checkout.** The cart's displayed totals are a preview; the
`CheckoutService` re-reads current prices from the database, recomputes, and rejects the checkout
if the recomputed total differs from the total the user confirmed (the price changed underneath
them) rather than silently charging a different amount.

### 3.1 Discount percent

A percent discount is converted once: `round(base × percent_basis_points / 10000)`. Only the
resulting centavo amount is stored. The percentage is not persisted as authoritative data.

---

## 4. Payments and change

A sale is settled by one or more **payment allocations**, each `(payment_method, amount)`.

```
Σ allocation.amount = total                                          // invariant
```

Payment method kinds:

| Kind | Examples | Affects drawer cash | Affects receivables |
| --- | --- | --- | --- |
| `cash` | Cash | yes, by `amount` | no |
| `ewallet` | GCash, Maya | no | no |
| `other` | Bank transfer | no | no |
| `credit` | Utang | no | yes, `+amount` to the customer |

Cash tendered and change:

```
cash_allocation  = total − Σ non-cash allocations
cash_tendered   ≥ cash_allocation
change           = cash_tendered − cash_allocation
```

The cash allocation (not the tendered amount) is what enters the drawer as a cash movement.
`cash_tendered` and `change` are stored on the sale for the receipt only.

A `credit` allocation requires a customer. Only one `credit` allocation per sale.

---

## 5. Cost of goods sold (COGS)

### 5.1 Method: moving weighted-average cost

Each product keeps an **inventory cost pool**:

```
on_hand_base_qty          (integer)
inventory_value_centavos  (integer)
average cost per base unit = inventory_value / on_hand          (exact ratio, never stored)
```

See [ADR-0004](decisions/0004-weighted-average-cost.md).

**Stock in** (purchase, opening stock, positive adjustment):

```
on_hand  += qty_in
value    += cost_in                  // purchase: actual total paid for that line
```

For non-purchase positive adjustments (found stock, count correction up), `cost_in` is valued at the
current average, or the reference cost if the pool is empty (§5.3).

**Stock out at average** (sale, damage, expiry, negative adjustment) when `on_hand ≥ qty_out`:

```
cost_out = round(value × qty_out / on_hand)
on_hand -= qty_out
value   -= cost_out
```

When `qty_out == on_hand`, `cost_out = value` exactly, so a pool emptied to zero quantity always
has zero value. No residual centavos are stranded.

### 5.2 Historical cost capture

Each `sale_items.cost_centavos` stores the `cost_out` computed in the same database transaction
that deducted the stock. Gross profit for past periods is computed only from these stored values.
Editing a product's reference cost, or later purchases at a new price, never changes them.

### 5.3 Reference cost and selling beyond stock

`products.reference_cost_centavos / reference_cost_base_qty` is the owner-entered "puhunan" (e.g.
₱135 per 20 sticks). It is updated automatically to the latest purchase line's unit cost. It is used
only when the pool cannot value a movement:

- **Overselling** (allowed only if the owner enables it; see business rule INV-06): when
  `qty_out > on_hand`, the covered part `max(on_hand, 0)` is costed from the pool (taking the whole
  remaining value), and the uncovered part at reference cost. The pool ends with
  `on_hand < 0, value = 0`.
- **Restocking a negative pool**: incoming units first fill the deficit. Those units were already
  expensed at reference cost, so only the remainder enters the pool:
  `value = round(cost_in × max(on_hand_after, 0) / qty_in)`. The difference between the actual cost
  of the deficit units and the reference cost already expensed is a known approximation, recorded
  on the movement as `cost_variance_centavos` so it is visible, not silent.
- A product with no purchase history and no reference cost has cost 0; the POS warns the owner
  that profit for that product will be overstated.

---

## 6. Returns

A return references specific `sale_items`. For a return of `r` base units from a line that sold
`s` base units (cumulative across all returns of that line, `Σ r ≤ s`):

```
refund      = net share:  allocate line.net across returned quantity
cost_back   = cost share: allocate line.cost across returned quantity
```

"Allocate across quantity" means the share for the units returned so far is
`round(total × returned_so_far / s) − round(total × returned_before / s)`. Returning the entire
line in any number of steps therefore refunds exactly `line.net` and reverses exactly `line.cost`.

Effects, all in one transaction:

| Item disposition | Inventory | Pool value |
| --- | --- | --- |
| Back to shelf (resellable) | `+r` base units | `+cost_back` |
| Damaged / discarded | no stock change | none; `cost_back` is recognized as inventory loss |

Refund settlement:

| Original sale paid by | Refund goes to |
| --- | --- |
| credit (utang), balance still owed | customer ledger `RETURN`, reduces balance |
| cash / e-wallet, or credit already paid | the chosen refund method; cash refunds are a drawer cash movement out |

If a sale had mixed payments, the refund reduces the outstanding credit first (up to the credit
portion still owed), then the remainder is refunded by the chosen method.

Returns are reported **in the period the return occurs**, not the period of the original sale.

---

## 7. Report metrics

All metrics are for a period `[start, end)` in **Asia/Manila** local dates, converted to UTC
millisecond bounds before querying. Asia/Manila is UTC+8 with no daylight saving, but conversion
goes through the timezone utility, never a hard-coded `+8`.

| Metric | Definition |
| --- | --- |
| **Gross sales** | `Σ sale_items.gross` for sales in the period |
| **Discounts** | `Σ line_discount + Σ order_discount_alloc` for sales in the period |
| **Returns** | `Σ refund` for returns in the period |
| **Net sales** | Gross sales − Discounts − Returns |
| **COGS** | `Σ sale_items.cost` for sales in period − `Σ cost_back` of **resellable** returns in period |
| **Gross profit** | Net sales − COGS |
| **Operating expenses** | `Σ expenses.amount` (not voided) in the period |
| **Inventory losses** | value of damaged, expired and negative-adjustment movements, plus `cost_back` of discarded returns, minus value of positive adjustments, in the period |
| **Estimated net profit** | Gross profit − Operating expenses − Inventory losses |
| **Transaction count** | number of sales in the period (returns not subtracted) |

Rules the reports must never break:

- **Sales are not profit.** No screen labels gross or net sales as "kita".
- **Receivables are not cash.** A credit sale increases net sales immediately (accrual), but
  increases *receivables*, not *cash collected*. The dashboard shows "Sales" and "Cash collected"
  as separate figures.
- **Stock purchases are not expenses.** Buying inventory moves money into inventory value; it
  becomes cost only when the goods are sold (COGS) or lost (inventory losses). Counting restocking
  as a gastos would double-count cost.
- Net profit is labelled **estimated**: it excludes owner drawings, taxes and depreciation.

### 7.1 Inventory valuation

`Σ products.inventory_value_centavos` for products with `on_hand > 0`. Reported at average cost.

### 7.2 Best-selling products

Ranked by net sales (default) or quantity, per period, net of returns.

---

## 8. Customer receivables (utang)

Balance-forward model. See [ADR-0005](decisions/0005-balance-forward-customer-ledger.md).

```
customer balance = Σ customer_ledger.amount for that customer
```

| Entry | Sign | Source |
| --- | --- | --- |
| `OPENING_BALANCE` | + | existing utang carried over at onboarding |
| `CHARGE` | + | credit allocation of a sale |
| `PAYMENT` | − | collection (bayad) |
| `RETURN` | − | refund of returned goods against utang |
| `ADJUSTMENT` | ± | correction; requires a reason |

**Accounts receivable** = Σ positive customer balances.

A collection can't exceed the outstanding balance. Store credit and overpayment are out of scope
for v1. A collection paid in cash is a drawer cash movement in.

---

## 9. Cash drawer

See [ADR-0006](decisions/0006-cash-sessions.md).

```
expected cash = session.opening_cash + Σ cash_movements.amount (signed) in the session
discrepancy   = counted cash − expected cash         (+ over, − short)
```

| Cash movement | Sign |
| --- | --- |
| `SALE` (cash allocation) | + |
| `COLLECTION` (cash bayad) | + |
| `CASH_IN` (owner adds float) | + |
| `REFUND` (cash refund) | − |
| `EXPENSE` (cash gastos) | − |
| `PURCHASE` (restock paid from drawer) | − |
| `WITHDRAWAL` (owner takes cash) | − |
| `ADJUSTMENT` | ± with reason |
| `EXPENSE_VOID` | + reverses a voided cash expense |

Only `cash`-kind payment methods create cash movements. GCash and other e-wallet money is never
part of the drawer.

A closed session's discrepancy is reported as **cash over/short**. It is shown on the closing
report. It is not mixed into net profit: it is an unexplained difference, and the owner investigates
it.
