# ADR-0003: Integer centavos and integer base-unit quantities

- Status: Accepted
- Date: 2026-12-19

## Context

Floating-point money produces errors such as `0.1 + 0.2 ≠ 0.3`. Those errors compound in totals and
reports. Sari-sari stores also sell the same product in several units (stick, pack and ream
of cigarettes; grams and kilos of rice), so quantities can't assume a single unit.

## Decision

- **Money** is `int` centavos, wrapped in a `Money` value type. One rounding rule: half away from
  zero, with integer arithmetic. Splits use the largest-remainder method so parts always sum to the
  whole.
- **Quantity** is `int` in the product's **base unit**, the smallest unit ever sold. Every other
  unit has an integer `factor`. A fractional sale such as 0.25 kg becomes 250 base units (grams).
- **Per-base-unit costs** that are fractional centavos are kept as exact ratios
  `(amount_centavos, base_qty)`, and rounded only when an amount is produced.

## Alternatives considered

| Option | Rejected because |
| --- | --- |
| `double` | Inexact; forbidden by the brief. |
| `Decimal` package | Exact but heavier, easy to mix with `double`, and still needs a rounding policy. Integers plus one helper are simpler and faster. |
| Fixed-point quantity (milli-units) | Unnecessary: choosing the smallest sold unit as base makes quantities whole. |

## Consequences

- Choosing the base unit matters, and it can't change once the product has movements. The product
  form guides this ("What's the smallest amount you sell?").
- Display converts `base_qty / factor` to a decimal string only at the presentation layer.
- Parsing user input never goes through `double.parse`.
