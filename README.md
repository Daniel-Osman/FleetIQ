# FleetIQ

NYC yellow-taxi demand and revenue over five years (2018-2022), built in BigQuery over the
public TLC tables: 279,279,726 bronze rows, a silver layer that applies seven ordered reject
rules and counts what it drops, and gold marts at zone, day and hour grain. Every number below
is produced by SQL in this repo; no figure was typed in from a spreadsheet.

![FleetIQ case study: daily trips, seasonality and weekday demand](docs/screenshots/case-study-1440.png)
*The case study page in `site/index.html` - every figure drawn from `site/data/exec.json`, 1,797 daily rows.*

## Results

| Figure | Value | Source |
|---|---|---|
| Bronze rows, 2018-2022 | 279,279,726 | `evals/cases.psd1` (`bronze_total`) |
| Accepted trips after the reject rules | 272,085,511 | `evals/cases.psd1` (`silver_total`, `gold_trips_total`) |
| Gross fare, accepted trips | 4,991,498,321.60 | `NOW.md`, M-03 verified block |
| Gross fare per accepted trip | 18.35 | `site/index.html`; gross divided by trips |
| Rejected rows, sum of the seven counters | 7,194,215 | `evals/cases.psd1` (`rejects_sum`) |
| Zones in the dimension | 260 | `evals/cases.psd1` (`gold_zone_dim_rows`) |
| Zone-day mart rows | 402,813 | `evals/cases.psd1` (`gold_zone_daily_rows`) |
| Zone-hour cells populated | 42,173 of 43,680 | `docs/model/dictionary.md` (42,173); `docs/decisions.md` D32 (43,680) |

Partition pruning, measured 2026-12-04 on `gold.zone_daily` against an unpartitioned twin
(`docs/costs/benchmark.md`):

- Arm B read 176,616 B for May 2019; arm A read 9,667,512 B. That is 54.7x fewer bytes.
- Both returned the same 7,359 rows and the same fare sum, 100,750,731.24.
- Both billed BigQuery's 10 MiB per-job minimum, so the claim is bytes processed, not money.

## What is in the repo

| Path | Contents |
|---|---|
| `sql/` | SQL layered by dataset: `bronze/`, `silver/`, `gold/`, `bench/`, plus `evals/`, `tests/`, `exports/` |
| `evals/` | frozen counters and their manifest: the test oracle. A changed number is a spec change |
| `scripts/` | `bq.ps1` (the capped query wrapper) and the setup, build, gate, preflight and bench runners |
| `docs/` | data model, decisions, cost benchmark, specs, evidence captures, runbook |
| `site/` | the static case study page and the daily extract that feeds it |
| `notebooks/` | the BigQuery walkthrough |

## Reproduce

Every query goes through `scripts/bq.ps1`, which sets `--maximum_bytes_billed`, stamps the
submitted SQL with its path and SHA-256, writes `docs/costs/run-log.csv`, and refuses a job that
would push the project past **250 GiB this month**.

```powershell
./scripts/bq.ps1 guard                     # decision table, no BigQuery call
./scripts/build.ps1 -Phase bronze,silver,gold
./scripts/gate.ps1 -Phase foundation
```

Any query costs money. The 250 GiB ceiling is self-imposed and deliberately stricter than the
free tier; it exists because a query that runs is a query that can bill. Its blind spots and
overrides are recorded in `docs/decisions.md` (D11, D26) and `docs/runbook.md`.

## Status

The unfinished parts, stated plainly:

- **Pruning: measured, PASS withheld.** The arms agree and the byte difference is real. The run's
  refusal probe was rejected before execution, so its spend is unverified; by decision D37 that
  withholds `bench PASS`. The measurement record is the arms, and the withheld line is the record
  (`docs/costs/benchmark.md`).
- **Gold marts: built, UNPROVEN, no defect.** Four marts built and gated, and an independent
  session reproduced the captures, but the plan gate was never cleared (D33), so nothing is signed
  as plan-approved (`NOW.md`).
- **Counts are trips.** 272,085,511 is accepted taxi trips, not riders and not unique customers.
- **The dashboard is not built.** The Data Studio canvas was abandoned (D38); `site/` carries the
  case study instead.

## Data source

`bigquery-public-data.new_york_taxi_trips`, shards 2018-2022. The 2023 shard exists and is empty,
which is why the range stops at 2022 (D3).
