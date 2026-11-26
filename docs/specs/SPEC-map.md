status: generated from docs/product/source/2026-11-19-fleetiq-enterprise-data-intelligence.md on 2026-11-21

# SPEC map — FleetIQ

Capability map (Phase 0). Ids are permanent. Build order follows dependencies, not the source material's
milestone numbers; the source material's M1 = `data-foundation`, M2 = the three dashboard capabilities,
M3 = `scale-benchmark`, M4 = `demand-forecast`, M5 = `decision-simulator`.

Daniel approved the slice order 2026-11-21: slice 1 = `data-foundation` plus dashboards 01 and
02. That approves this map. Rows not marked `next` have no spec on purpose.

| # | id | What it is | Depends on | Status | Spec |
|---|---|---|---|---|---|
| 1 | `data-foundation` | GCP project + billing + budget alert; bronze public tables read in place; documented fact/dimension model; silver validation views with measured rejects; gold marts; SQL tests; one cost measurement | — | next | [SPEC-data-foundation.md](SPEC-data-foundation.md) |
| 2 | `executive-command-center` | Dashboard 01: trips, gross fare volume, growth, seasonality, significant changes — plus the gold mart that feeds it | 1 | next (provisional) | [SPEC-executive-command-center.md](SPEC-executive-command-center.md) |
| 3 | `geographic-demand-intelligence` | Dashboard 02: pickups by zone / hour / weekday / borough on `taxi_zone_geom` — plus the gold mart that feeds it | 1 | next (provisional) | [SPEC-geographic-demand-intelligence.md](SPEC-geographic-demand-intelligence.md) |
| 4 | `data-governance` | Data dictionary, lineage, IAM story; the ERD and dictionary rows land with the module they describe | 1 | planned | — |
| 5 | `reliability-observatory` | Dashboard 05: freshness, invalid-record rate, pipeline state, bytes scanned, spend | 1 | planned | — |
| 6 | `scale-benchmark` | Multi-year range toward 100M+ and the written partition/cluster/reporting benchmark (source material §6). Slice 1 records one measurement; the report is this module | 1 | planned | — |
| 7 | `demand-forecast` | BigQuery ML demand forecast, scored against seasonal-naive on a held-out period (source material §7 M4) | 1 | planned | — |
| 8 | `decision-simulator` | Dashboard 04 allocation simulator, backtested against last-week-volume baseline, with uncertainty (source material §5, §7 M5) | 3, 7 | planned | — |
| 9 | `portfolio-case-study` | Published case study + repo README: business question, data, assumptions, recommendation, limitations (source material §8) | 2, 3, 8 | planned | — |

## Planned rows, three lines each

- `data-governance` — Data dictionary and lineage for every table and column the marts touch, plus
  the IAM statement needed to reproduce the build. Waits because the dictionary is written from
  the built tables, not guessed. Starts when `data-foundation` is reviewed.
- `reliability-observatory` — Dashboard 05 over a quality/cost mart: freshness per source table,
  invalid-record counts, bytes scanned per build, spend to date. Waits because it needs the
  silver reject counts and a second month of build history to be meaningful. Starts after slice 1
  review.
- `scale-benchmark` — Extend the marts to the full public range (2011–2022) and write the
  optimisation report: naive vs partitioned+clustered vs pre-aggregated, bytes and runtime.
  Waits because the storage cap and free-tier accounting must be re-checked against the first
  measurement. Starts when Daniel accepts the slice-1 cost numbers.
- `demand-forecast` — ARIMA_PLUS or boosted-tree model on daily/hourly demand, compared with
  seasonal-naive, scored on a holdout. Waits because it needs a stable daily mart. Starts after
  `scale-benchmark` settles the training range.
- `decision-simulator` — Parameterised allocation over zone demand with a stated objective,
  backtested, shown as a Data Studio dashboard with parameters. Waits because it consumes the
  forecast. Starts after `demand-forecast` has an accuracy number.
- `portfolio-case-study` — The public write-up and repo front page. Waits for measured results.
  Starts after `decision-simulator`.

## Reuse

`node shipwright/bin/star-match.mjs match "build a BigQuery data warehouse for 100 million NYC
taxi trip records: bronze silver gold SQL layers, data quality tests, geospatial zone analysis,
partitioned clustered tables, dashboard reporting"` on 2026-11-21 returned 12 of 280 matches,
none of them a warehouse, dbt, geospatial-SQL or BI-authoring repo: top hits were
`keplergl/kepler.gl` (18.6, a map UI we do not need), `t8y2/dbx`, `ultralytics/ultralytics`,
`datachain-ai/datachain`, `marimo-team/marimo`, `bilawalsidhu/gods-eye-view` (LOCAL). Verdict:
the star corpus has no repo for this job — accepted none, rejected all, and the stack is plain
BigQuery SQL + the Data Studio connector, which is what the source material names anyway.
