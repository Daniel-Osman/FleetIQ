# Plan - M-04 forecast, M-05 decision engine, M-06 portfolio completion

Written by Helm 2026-12-06, authorized by Daniel the same day. Closes the gap between what shipped
and what `docs/product/source/2026-11-19-fleetiq-enterprise-data-intelligence.md` asks for, inside
the existing rulings: D38 stands, so no Data Studio canvas is built and the delivery stays
`site/index.html`.

## The gap this plan closes

| Source | Today |
|---|---|
| M4 - BigQuery ML forecast vs seasonal-naive, holdout | not started, zero ML. calls in the repo |
| M5 - allocation simulator, backtest, executive recommendation | not started |
| §6 "five usable dashboards", §8 "live interactive report" | 0 of 5 built; two specs, canvas abandoned (D38) |

M1 foundation, M2 marts and tests, M3 scale and benchmark (PASS withheld by D37), the public repo,
the cost/performance report and the business case study are already met or deliberately settled.
`site/index.html` carries three executive charts, so dashboard 01 exists as a page section, not as
a canvas; the gap is the four decisions the canvas was meant to serve.

## Rules that bind every arc

- Every query goes through `scripts/bq.ps1` with `--maximum_bytes_billed`. No inline SQL. December
  month-to-date is 45.14 GiB against the 250 GiB ceiling.
- No new table without a storage estimate first.
- `evals/cases.psd1` cases may be added; an existing value may not change without a recorded reason.
- A modelled number is labelled modelled. Forecast and allocation outputs are modelled; only holdout
  error and backtest scores are measured.
- The page stays one self-contained file: no CDN, no library, no fetch, offline from `file://`.
- Nothing is published. Commit and push need Daniel's word.

## Arc A - M-04 predictive demand intelligence (first)
Spec `docs/specs/SPEC-demand-forecast.md`, gate `plan-reviewer-sol`.
A1 spec with a frozen holdout (2022-09-09..2022-12-01, 84 days) and every metric defined by formula ·
A2 `gold.forecast_daily` from ML.ARIMA_PLUS over `gold.exec_daily` · A3 seasonal-naive baseline as
its own SQL, same weekday 52 weeks back · A4 holdout evaluation, MAE/MAPE/MASE against the baseline,
new eval cases · A5 `site/data/forecast.json` plus `sql/exports/forecast_extract.sql`; the chart
itself is C3 (Daniel, 2026-12-06) · A6 cost record from `docs/costs/run-log.csv` plus a limitations
paragraph.
Limitation on the page: these are accepted pickups, so the forecast is of completed demand.

## Arc B - M-05 decision intelligence
Spec `docs/specs/SPEC-allocation-engine.md`, gate `plan-reviewer-sol`.
B1 rule and strategies (balanced / volume / yield), integer, deterministic · B2 allocation SQL over
`gold.zone_hour_profile` and `gold.zone_daily`, sums exactly to N · B3 backtest week W from W-1
against proportional-to-last-week volume · B4 page section with a fleet-size slider, labelled
simulation · B5 written reading: what it shows and what it cannot.
Completed trips are not total demand; no claim of savings.

## Arc C - M-06 portfolio completion
C1 decision D40: dashboards 02-05 ship as page sections, canvas stays NOT BUILT · C2 section 02
geographic demand from zone centroids, no tiles · C3 section 03 forecast · C4 section 04 decision
lab · C5 screenshots regenerated and README status rewritten to match.

## Sequence
A, then B, then C. Page edits land serially in one pass at C; A and B produce data and their own
chart modules first. Each arc is its own milestone with its own gate and reviewer PASS.

## Out of scope, named so nothing is dropped silently
Python + Cloud Storage ingestion, Dataform, GitHub Actions (the warehouse reads the public TLC
tables directly); weather enrichment; the Data Studio canvas and any live report (D38); scale beyond
279,279,726 rows (100M+ already exceeded).

## Spend estimate
Arc A's own ceiling, from `SPEC-demand-forecast.md` §Spend envelope rev 3a, is **4 GiB
(4,294,967,296 B)**: every wrapper call - payload, guard, tests, evals, scratch pair and negative
proofs - is counted, 23 invocations worst-case at **4,022,337,536 B (3,836 MiB)**, leaving 260 MiB
headroom. The materialisation row is 64 MiB, not 48 MiB, by Daniel's D41: 48 MiB was below the
engine's 50 MiB minimum, so the first attempt was refused, not failed. The 4 GiB ceiling is unchanged. Daniel rules on that ceiling (D39); the earlier "under 1 GiB" figure did not cover the
guard's own 100 MiB cap per call. Arcs B and C are estimated, not measured, under 1 GiB each:
allocation and backtest read marts under 0.5 GiB. Caps per query; project ceiling 250 GiB. An
estimate that proves wrong stops the arc and comes back to Daniel.

**Deferred spend, named so it is not discovered at the end.** The full gate runs
`sql/tests/test_gold_oracle.sql`, which re-reads silver at a 25 GiB cap and billed **18,344 MiB**
(about $0.11) on 2026-11-26. Daniel ruled on 2026-12-06 that it is **not authorized now**: this arc
does not run it. It is deferred to **at or before the M-04 milestone gate**, where it must run once
and have its bytes quoted, so M-04 is not signed off on a gate that skipped the oracle. Nothing else
in the gate changes. If the milestone cannot reach a PASS without it, the arc stops and reports
rather than working around it.
