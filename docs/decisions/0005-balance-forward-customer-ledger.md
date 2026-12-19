# ADR-0005: Balance-forward customer (utang) ledger

- Status: Accepted
- Date: 2026-12-19

## Context

Sari-sari credit works like a running tab ("listahan"). Customers pay "₱200 sa utang ko", not
"pay receipt S-000123". Balances must be auditable, not a manually edited number (brief §7.5).

## Decision

An append-only `customer_ledger` with signed entries (`OPENING_BALANCE`, `CHARGE`, `PAYMENT`,
`RETURN`, `ADJUSTMENT`). The balance is the sum of the entries. `customers.balance_centavos` is a
cache written in the same transaction, with a `balance_after` snapshot on each row for an easy
statement view. Payments reduce the overall balance and are not allocated to individual sales.

## Alternatives considered

| Option | Rejected because |
| --- | --- |
| Open-item (per-invoice) allocation | Matches accounting systems, not how stores operate. Adds allocation UI and tables for no owner benefit. |
| Editable balance field only | Not auditable; explicitly forbidden. |

## Consequences

- Ageing by invoice isn't available. Ageing by "oldest unpaid charge" can be approximated later if
  needed.
- Overpayment and store credit are out of scope: a collection can't exceed the balance.
- Returns against utang reduce the balance through a `RETURN` entry linked to the return.
