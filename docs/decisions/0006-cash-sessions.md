# ADR-0006: Cash sessions with automatic opening

- Status: Accepted
- Date: 2026-12-19

## Context

Owners need to know how much physical cash should be in the drawer, and they need to see over/short
when they count. Forcing an "open shift" step before every first sale adds friction that a
one-person store will skip or resent.

## Decision

- Cash is tracked in `cash_sessions` (opening cash, expected, counted, discrepancy) and an
  append-only `cash_movements` ledger.
- At most one open session (partial unique index).
- When a cash movement is needed and no session is open, one opens automatically with
  `opening_cash` = the previous session's counted cash (0 if none), and the owner is notified.
- Closing (daily, when the owner chooses) snapshots expected cash, stores the count and the
  discrepancy, and makes the session immutable.
- Only `cash`-kind payment methods produce cash movements. GCash never does (INV-13).

## Alternatives considered

| Option | Rejected because |
| --- | --- |
| Mandatory shift open/close | Too much friction for the target user. |
| No sessions, derive cash from all-time movements | No point at which to reconcile, so over/short can't be measured. |
| Calendar-day sessions | Stores open past midnight, and some owners count every few days. |

## Consequences

- If a session stays open for several days, the reconciliation simply covers that span.
- Voiding a cash expense after its session closed posts the reversal to the current session.
- Cash over/short is reported separately from profit.
