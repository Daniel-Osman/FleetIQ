status: generated from docs/product/source/2026-11-19-fleetiq-enterprise-data-intelligence.md on 2026-11-21
status: provisional — screen-valued, waits for design approval

# SPEC — executive-command-center

## Objective

Dashboard 01 of five. "Present total completed trips, gross fare volume, growth trends,
seasonality, and significant changes" (source material §4). The decision it answers, in the source material's words:
"Which markets or time periods deserve management attention?" The mart behind it is this
module's buildable half; the canvas is Daniel's.

Provisional because the chart inventory is a draft until the screens are seen and approved
(`docs/design/screen-inventory.md`); a design-first approval replaces this file.

## Mart contract (`gold.exec_daily`, one row per service date)

| Column | Type | Meaning |
|---|---|---|
| `service_date` | DATE | pickup date, America/New_York |
| `trips` | INT64 | silver rows that date |
| `gross_fare` | NUMERIC | `SUM(fare_amount)` |
| `gross_total` | NUMERIC | `SUM(total_amount)` |
| `avg_fare` | NUMERIC | `gross_fare / trips`, rounded 2 |
| `avg_distance_mi` | NUMERIC | mean `trip_distance` |
| `avg_duration_min` | NUMERIC | mean pickup→dropoff minutes |

Month, weekday, week and year-to-date growth are computed in the report from
`service_date` — not stored twice. Partitioned by `service_date`.

## Decisions it must answer

| # | Decision | Chart | Grain |
|---|---|---|---|
| 1 | Is volume up or down against last year, and by how much? | KPI: trips + YoY % | month |
| 2 | Which months carry the peak, so staffing and vehicle supply can follow? | seasonality: month × year line | month |
| 3 | Did gross fare per trip move with volume, or against it? | dual axis: trips and avg fare | month |
| 4 | Which single days broke the pattern enough to explain? | anomaly table: date, trips, z-score vs same weekday | date |
| 5 | Is the mix shifting (weekday vs weekend)? | bar: weekday mean trips | weekday |
| 6 | What is the fare volume number the case study quotes? | scorecard: gross_total, period total | day |

## Success criteria

- `gold.exec_daily` passes the reconciliation eval: `SUM(trips)` equals the silver row count.
- Every chart in `docs/looker/01-executive-command-center.md` names field, aggregation, filter,
  chart type and the decision it answers.
- The report reads correctly with the default date range and with "last 12 months".

## Open questions

- Year-over-year needs 5 years in one view; does the reader want a year slicer or a fixed window?
  Daniel to decide on the canvas.
- Weekend definition: Sat+Sun only, or Fri night into Sat morning? Draft assumes Sat+Sun by
  pickup date.
