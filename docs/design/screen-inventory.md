status: generated from dump/2026-11-19-fleetiq-enterprise-data-intelligence.md on 2026-11-21

# Screen inventory — FleetIQ report

**DRAFT — not approved.** Approval takes: Daniel opens each dashboard on the canvas with real
`gold.*` data, confirms chart, field and filter, and signs the derived spec. Nothing here is a
layout guess: each row names the decision, the mart, and the five states.

Surface: one Data Studio report, six pages. No app, no login of our own; sharing is the report's.

| # | Screen | Decision it answers | Reads | Status |
|---|---|---|---|---|
| 01 | Executive Command Center | Which markets or time periods deserve management attention? | `gold.exec_daily` | spec provisional |
| 02 | Geographic Demand Intelligence | Which zones have the strongest observed pickup activity? | `gold.zone_daily`, `gold.zone_hour_profile` | spec provisional |
| 03 | Predictive Demand Analytics | What demand patterns should operations prepare for? | forecast tables (not built) | not started |
| 04 | Decision Simulation Lab | Which allocation scenario performs best under stated assumptions? | simulator outputs (not built) | not started |
| 05 | Data Reliability & Cost Observatory | Can we trust the numbers, and is the platform cost-efficient? | quality/cost mart (not built) | not started |
| 06 | Report cover / how to read | What am I looking at, what is measured versus modelled? | none (text) | not started |

## Five states per screen

| Screen | Loading | Empty | Error | Permission denied | Success |
|---|---|---|---|---|---|
| 01 | BigQuery first query runs 2–5 s; scorecards show a spinner | date range with no trips → "No trips in this range" note, charts blank, controls live | connector error banner; the page keeps its last good render only if the cache is warm | reader not signed in → report asks for Google sign-in; public link is view-only | six charts render, KPI row matches `gold.exec_daily` totals |
| 02 | map tiles load after the data; bubble layer draws last | zone filter matching nothing → empty map with the zone name in the control | geocode/field error shown as a red data-source badge; map area untouched | same as 01 | bubbles sized by trips, borough bar reconciles to the KPI total |
| 03–05 | placeholder until built | placeholder | placeholder | placeholder | placeholder |

Cross-screen: a date-range control on 01 and 02 defaults to the last 12 months of available data
(2022-01-01 → 2022-12-31 in slice 1's range); the cover states the source range and that data
ends in 2022 because `tlc_yellow_trips_2023` is empty.

Noted for approval: the dump's screenshots are "visual design references, not actual FleetIQ
dashboards" (dump §4 caption) — do not copy their style.
