# ADR-0004: Moving weighted-average cost for COGS

- Status: Accepted
- Date: 2026-12-19

## Context

Gross profit needs the historical cost of each item sold. Purchase prices change often. Owners
restock the same product at different prices while older stock is still on the shelf. Updating a
product's cost must never rewrite past profit (INV-10).

## Decision

Each product keeps an integer cost pool (`on_hand_base_qty`, `inventory_value_centavos`). Purchases
add their actual cost to the pool. Stock leaving the pool is valued at
`round(value × qty / on_hand)`, and that amount is stored on the sale line. Full algorithm, including
overselling and the owner-entered reference cost: [financial-calculations §5](../financial-calculations.md).

## Alternatives considered

| Option | Rejected because |
| --- | --- |
| Snapshot of "current cost" field | Simple, but wrong as soon as old and new stock are mixed. Profit then depends on when the owner edited a field. |
| FIFO lots | More accurate per lot, but needs lot tables and lot consumption on every sale and return. Too complex for the benefit at sari-sari scale, and it confuses owners. |
| Standard cost | Needs variance accounting that the target user won't do. |

## Consequences

- One integer pair per product. The pool is rebuildable from `inventory_movements`, which is tested.
- Inventory valuation falls out directly as `Σ inventory_value_centavos`.
- Overselling (when allowed) uses the reference cost and records any later variance on the restock
  movement. This is a documented approximation, not a hidden one.
