# ADR 0002: Store money as whole santim

- Status: accepted
- Date: 2026-12-08

## Context

Prices and revenue are in Ethiopian birr. Floating-point numbers can't represent amounts like 0.10 exactly, and the errors add up in totals and reports.

## Decision

Every amount is stored as an integer number of **santim** (1 ETB = 100 santim) in `*_santim` columns. The API keeps the app's contract and sends ETB numbers (`priceETB`, `totalRevenueETB`). Conversion happens only at the API edge. A booking copies the service's price at booking time.

## Consequences

- Sums and reports are exact.
- Every endpoint that reads or writes money needs a conversion, which tests cover.
- Payment providers that use decimal strings convert at their adapter.
