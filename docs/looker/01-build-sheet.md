# 01 build sheet - executive command center

Spec: docs/looker/01-executive-command-center.md, six charts in spec order; decisions from
docs/specs/SPEC-executive-command-center.md, section "Decisions it must answer".
Mart: gold.exec_daily, one row per service date, 1,797 rows, partitioned by service_date, DAY;
nine fields per docs/model/dictionary.md, section gold.exec_daily, checked 2026-12-02.

Data Studio - checked https://docs.cloud.google.com/data-studio/welcome 2026-12-04

Canvas: NOT BUILT - the Data Studio build was abandoned on 2026-12-05 after three automation passes failed on the editor's transient menus (D38). The delivery is the static case study at site/index.html; this spec is unchanged.

Product name: Data Studio, the name the page above gives on 2026-12-04; D9 records the April 2026 rename from Looker Studio, used below.
Status: abandoned build sheet (D38), kept as the record of what was intended; no report exists, so no number here is measured by it - each figure is quoted or left for the reviewer.

## Data source

One BigQuery connection, project `827696433055` (project number, docs/runbook.md:44; id
`fleetiq-analytics-2026`), table `gold.exec_daily`, all nine fields and no others: `service_date`,
`trips`, `gross_fare`, `gross_total`, `avg_fare`, `avg_distance_mi`, `avg_duration_min`,
`distance_sum`, `duration_sum`.

No source-side partition filter and no custom SQL: the range control owns `service_date` on every
chart, and a filter in the source would sit under that control, invisible. The billing link (D29)
makes a connection possible; it verifies none.

Month, year and weekday are date parts of `service_date`, not saved fields; the four calculations
are the only saved ones, and YoY % (chart 1) and the z-score (chart 4) are card and blend settings.

| Name | Formula | Used by | Note |
|---|---|---|---|
| Trips | `SUM(trips)` | 1, 2, 3, 4, 5 | the accepted-trip counter, never a demand count |
| Fare per trip | `SUM(gross_fare) / SUM(trips)` | 3 | sum of fares over sum of trips, the only correct ratio |
| Total | `SUM(gross_total)` | 6 | all-in amount as published: fare plus extras, taxes, tolls, tip |
| Trips per weekday | `SUM(trips) / COUNT_DISTINCT(service_date)` | 5 | mean trips in a day of that weekday |

`avg_fare` is never averaged: a mean of daily means weights each date equally whatever its trips, so
it is a different number, and `dictionary.md` calls that number "different, wrong".

## Build order

| Order | Chart | Dimension | Metric | Breakdown | Axis labels |
|---|---|---|---|---|---|
| 1 | 1 - KPI scorecard, two cards | month of `service_date` | Trips `SUM(trips)`; YoY % from the comparison | none | none; date comparison "previous year", aligned on month |
| 2 | 6 - scorecard, one value | none, period total | Total `SUM(gross_total)` | none | none; range is the control's window |
| 3 | 3 - combo, dual axis | month of `service_date` | left Trips; right Fare per trip | none | left "Trips", right "USD per trip" |
| 4 | 2 - line | month of year, 1-12 | Trips | year, one line each | x "Month", y "Trips" |
| 5 | 5 - bar | weekday of `service_date` | Trips per weekday | Sat/Sun bars marked | x weekday, y "Mean trips per weekday" |
| 6 | 4 - table | `service_date`, day | Trips; z-score | weekday, the blend key | columns `service_date`, `Trips`, `z-score`; sorted by absolute z-score |

## Chart 4 does not fit one table

Chart 4 wants two grains at once: one row per `service_date` with its `trips`, beside the mean and
spread of `trips` for that weekday; one table groups by one dimension, so the two need a blend.

- Spec route: blend two sources from `gold.exec_daily` on weekday - day grain (`service_date`, Trips)
  and weekday grain (weekday, mean and standard deviation); z = (Trips - weekday mean) / weekday
  standard deviation, a blend calculation. A per-group standard deviation was never verified, because no canvas was built.
- Recorded departure: a capped `bq` query through `scripts/bq.ps1` writes one row per `service_date`
  with `trips` and its z-score, and chart 4 reads that table. A new BigQuery object is a data-model
  change with a storage estimate and its own approval: named here, built nowhere. The route is
  to be chosen at build time; both are recorded together, the one taken and the one not.

## The range control

One control, on `service_date`: date range, default `2018-01-01` to `2022-12-31`, the five-year
reading chart 2 names, bound to all six charts and both blend sources. No second control, no year
slicer, no zone filter. Where chart 1 names "two complete years", that is a floor for the YoY
pair, not a second default window: the reader narrows this one control to reach it.

The boundary follows the spec and the recorded span: chart 2 says "all five years by default", and
`docs/specs/SPEC-data-foundation.md:21` records 2018-2022 as the usable span, `tlc_yellow_trips_2023`
empty, so five years is 2018-2022. At build time, a bounded check compares
`MIN(service_date)`/`MAX(service_date)` against that span under the same cap and records the reading
with its run-log row; none has been run. A mart short of 2018-2022 is a finding, not a setting change.

## Reviewer numbers: re-measure, never reuse

Each figure is a target to re-run, not a result to copy. Rule, quoted from `AGENTS.md`:

> **No query without a cap.** Every `bq query` goes through `scripts/bq.ps1`, which passes
> `--maximum_bytes_billed`, stamps the SQL with the file's relative path and SHA-256 as
> `-- fleetiq-file:<path> sha256:<hash>`, writes `docs/costs/run-log.csv`, and enforces a 250 GiB
> monthly project ceiling by querying `INFORMATION_SCHEMA`, never by summing the CSV. Inline SQL in a
> shell command is banned twice over: the tool scanner rejects backticks, and the cap is easy to
> forget.

| Check | Query, through `scripts/bq.ps1` with its cap | Expected | If it fails |
|---|---|---|---|
| Trips reconcile | `SUM(trips)` over the whole table, no date filter | `272085511`, the frozen silver counter in `evals/cases.psd1` (`silver_total`, `gold_trips_total`) | the mart is defective; no chart fixes it |
| Chart 6 total | `SUM(gross_total)` over the control's full range | unknown until measured; the figure chart 6 quotes | record it with the range it covers, boundaries as run |
| `2019-05` witness | May 2019 on `gold.exec_daily`: `SUM(gross_fare)` | unknown until measured; benchmark.md gives 7,359 rows and fare `100,750,731.24` on `gold.zone_daily` | if the fare differs, the marts disagree; check chart 3 first |

The witness is a fare sum (`gross_fare`), not `gross_total`: it checks chart 3's numerator only.
Volume is covered by the whole-table `272085511` reconcile, not by the witness. Equal marts are
expected, not claimed, and a number not measured stays unknown.

## Five conditions that would have flipped the canvas line

The `Canvas:` line in docs/looker/01-executive-command-center.md was to stay until all five hold; the build was abandoned on 2026-12-05 (D38), so the five below record what was intended, not pending work. Publish and share stayed unauthorized; a private report, readable by the build, would have sufficed.

1. all six charts render, no error tile, chart 4 by its chosen route.
2. every reviewer check recorded with its cap and its run-log row: job id and bytes billed.
3. chart 4's route recorded, with the route not taken.
4. a capture in `docs/evidence/`: report image plus check output, one file or a pair.
5. the `Canvas:` line changes alone, no chart cell, carrying its date and a report link.

## What this report cannot show

- Completed trips are not demand: the mart holds accepted trips only, and silver rejected 7,194,215
  rows (frozen M-01 counter, evals/cases.psd1), so no chart is a demand figure.
- Zones 264 and 265 are dropped at silver; their 3,527,294 rows sit in `gold.reject_summary` under reject_unknown_zone_bucket.
- No chart recovers either group; not a mart fault, but the source data and the accepted-trip rule.

## Sources

- Charts and decisions: docs/looker/01-executive-command-center.md;
  docs/specs/SPEC-executive-command-center.md, section "Decisions it must answer".
- Fields, grain and witness: docs/model/dictionary.md (gold.exec_daily); docs/costs/benchmark.md.
- Counters, cap rule, project number, year span: evals/cases.psd1; AGENTS.md, first bullet;
  docs/runbook.md:44; docs/specs/SPEC-data-foundation.md:21.
