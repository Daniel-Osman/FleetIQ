status: generated from docs/product/source/2026-11-19-fleetiq-enterprise-data-intelligence.md on 2026-11-21

# SPEC — data-foundation

## Objective

Stand up the warehouse the five dashboards read from: a new GCP project with billing and a
budget alert, the NYC TLC public tables read in place as bronze, documented validation views as
silver, two gold marts for dashboards 01 and 02, SQL tests that fail when a rule breaks, and one
honest cost measurement. The source material's M1 asks for "ingestion, validate records, document schemas,
and design BigQuery Bronze/Silver/Gold layers" (source material §7 M1); the "no GCS ingestion" call is
Daniel's, 2026-11-21, because the public tables are already queryable for free.

Success = a reader can open the repo, run three commands, and see the same numbers the
dashboards show — with the rejects counted, not hidden.

## Domain decisions

| Decision | Value | Why |
|---|---|---|
| Source | `bigquery-public-data.new_york_taxi_trips.tlc_yellow_trips_2018..2022` | 279.3M rows; `tlc_yellow_trips_2023` is **empty** (`numRows` 0, `bq show` 2026-11-21), so 2018–2022 is the usable contiguous range |
| Not used (yet) | green, FHV 2015–2017 | different schemas, no zone ids in FHV; open question in the brief |
| Datasets | `bronze`, `silver`, `gold`, `bench` — four, all in `US` | the public dataset is `US`; cross-dataset joins require the same location (`bq show` on the dataset, 2026-11-21). The layer is the dataset, not an object prefix |
| Row count | 279,279,726 over 2018–2022 | sum of the five shard counts (`bq show` 2026-11-21); an earlier draft said 279,3xx,xxx and was wrong |
| Zone join | `pickup_location_id = zone_id` (both STRING) | `taxi_zone_geom` schema: `zone_id STRING`, `zone_name`, `borough`, `zone_geom GEOGRAPHY`, 263 rows |
| Geography | zone id → zone polygon centroid, not lat/long columns | post-2018 tables carry no lat/long; `taxi_zone_geom` is the only geometry source |
| Bronze | views over the public tables, nothing copied | free, no storage, no GCS |
| Silver | views, one shared reject harness | storage-free; views keep one definition of "valid" |
| Gold | materialised tables, partitioned by date, clustered | what the dashboard reads; measured against silver in `docs/costs/benchmark.md` |
| Storage budget | ≤ 8 GiB of owned tables | 10 GiB free tier; one 5.87 GiB benchmark copy plus small gold tables fits |

## Commands

```powershell
# one-time: project, APIs, billing link, dataset, budget alert (prints every command it runs)
./scripts/setup.ps1

# run one SQL file under a byte cap, printing bytes + elapsed
./scripts/bq.ps1 run sql/bronze/bronze_yellow_trips.sql
./scripts/bq.ps1 run sql/gold/gold_exec_daily.sql -MaxGiB 20

# the gate: every SQL test (0 rows = pass) + every eval case
./scripts/gate.ps1

# the cost measurement; writes docs/costs/benchmark.md numbers
./scripts/bench.ps1

# any ad-hoc query — never call bq without the wrapper
./scripts/bq.ps1 q "SELECT COUNT(*) FROM fleetiq.gold.exec_daily"
```

Raw form the wrapper emits (so a reader can reproduce by hand):

```powershell
bq query --use_legacy_sql=false --maximum_bytes_billed=5368709120 --format=csv "<sql>"
```

## Project structure

```
fleetiq/
  README.md              what it is, how to reproduce, results table
  NOW.md, HISTORY.md     state + evidence
  tasks/todo.md          the one ledger
  docs/specs/            approved specs (this file's siblings)
  docs/model/erd.md      fact/dimension ERD + grain statements
  docs/model/dictionary.md   every column of every table we own
  docs/costs/benchmark.md    the measurement, with its own honest caveats
  docs/looker/           chart-by-chart Data Studio build specs
  docs/runbook.md        every gcloud/bq command used, in order
  docs/decisions.md      decisions with date and reason
  sql/00_setup/          dataset + budget JSON
  sql/bronze/            views
  sql/silver/            validation views + reject harness
  sql/gold/              marts
  sql/tests/             assertions (0 rows = pass)
  evals/cases.psd1       ~20 expected-value cases
  scripts/               setup.ps1, bq.ps1, bench.ps1, gate.ps1
```

## Code style

One statement per file, lowercase keywords, one column per line, and every view says what it
drops and why in a header comment:

```sql
-- silver.yellow_trips_clean — one row per completed taxi trip.
-- Drops: zero distance, pickup outside 2018-01-01..2023-01-01,
--        duration > 6h or negative, null/unknown pickup zone, negative fare.
CREATE OR REPLACE VIEW `fleetiq.silver.yellow_trips_clean` AS
SELECT
  t.pickup_datetime,
  DATE(t.pickup_datetime, 'America/New_York') AS service_date,
  ...
FROM `fleetiq.bronze.yellow_trips_all` AS t
WHERE ...
```

Naming: layer is the **dataset** (`bronze.`, `silver.`, `gold.`, `bench.`); file names keep the
`bronze_`/`silver_`/`gold_` prefix; `test_<rule>` file names; `reject_<rule>` for each reject
counter row.

Reject rules, first match wins: out-of-range timestamp → missing dropoff → unknown-zone bucket
(`264`/`265`, counted separately) → null/unknown zone → negative fare → null fare → zero
distance. `264`/`265` are absent from `taxi_zone_geom`, so their rule must precede the
"not in dimension" rule or it is swallowed.

## Testing strategy

- **SQL assertions** (`sql/tests/`): each file returns the rows that violate the rule. Empty
  result = pass. `scripts/gate.ps1` runs each with `--maximum_bytes_billed` and fails on any row.
- **Evals** (`evals/cases.psd1`, ~20): named scalar expectations — row counts, reject counts,
  bounds ("no silver row outside the range"), totals that must reconcile
  (`SUM(gold trips) = COUNT(silver rows)`).
- **Negative proof**: one test is run against a deliberately broken predicate in a scratch table
  and must return rows; recorded in `HISTORY.md`.
- **Cost guard is a gate**: `gate.ps1` fails if any SQL file lacks a byte cap.

## Boundaries

- **Always**: pass `--maximum_bytes_billed`; record bytes scanned in the run log; keep owned
  storage under 8 GiB; keep the budget alert live.
- **Ask first**: any bucket, any API that bills (Dataproc, Dataflow, Vertex, BigQuery ML),
  storage over 8 GiB, changing the source range, anything that leaves the free tier.
- **Never**: delete or lower the budget alert; commit credentials; present a modelled estimate as
  a measured result; widen a reject rule to make a count look better.

## Success criteria

1. `gcloud projects describe <project>` shows an ACTIVE project and the open billing account.
2. A budget alert exists on `<billing-account-id>`, scoped to this project, and its name and
   amount are recorded in `docs/runbook.md`.
3. `bronze.yellow_trips_all` returns 279,279,726 rows, with exactly five literal `source_year`
   values, each branch matching its shard's `numRows`.
4. Silver reject counts are measured per rule, sum coherently, and every count has a test.
5. `gold.exec_daily` covers every service date that has trips; `gold.zone_*` reconciles with it.
6. Every query in the gate carries a bytes cap; `docs/costs/benchmark.md` shows naive vs
   partitioned+clustered vs pre-aggregated with bytes and elapsed, plus what did **not** improve.
7. All SQL tests and all eval cases pass on the final tree, output quoted in `HISTORY.md`.

## Open questions

- Dashboard month filtering: Data Studio date range on `service_date` assumes DATE type support in
  the connector — `checked https://docs.cloud.google.com/data-studio/welcome 2026-11-21` does
  not settle it; the build spec names the field and Daniel confirms on the canvas.
- Whether to add green trips in a later slice: open, depends on whether the map needs more zones.
