# 01 - Executive command center

Spec: docs/specs/SPEC-executive-command-center.md (provisional, screen-valued; dashboard 01 of five).
Mart: gold.exec_daily, one row per service date, partitioned by service_date.

Status: spec only. The Data Studio canvas was abandoned on 2026-12-05 (D38) and no report was
published or shared; no number here is measured by this document.

Data Studio - checked https://docs.cloud.google.com/data-studio/welcome 2026-12-04

Canvas: NOT BUILT - the Data Studio build was abandoned on 2026-12-05 after three automation passes failed on the editor's transient menus (D38). The delivery is the static case study at site/index.html; this spec is unchanged.

Product name: Data Studio, the name the page above gives on 2026-12-04; D9 records the April 2026
rename from Looker Studio. Every later mention of the product in this file uses Data Studio.

Billing was linked to the project on 2026-11-26 (D29). A link only makes a Data Studio connection
possible; it does not verify the canvas. The canvas was never built (D38), so there is no result
to check.

M-02a closed UNPROVEN, no defect, and M-02b's bench PASS is withheld by D37. This document claims
neither. It describes fields that docs/model/dictionary.md matched against the live schema on
2026-12-02: 9 fields for gold.exec_daily.

## Charts

### Chart 1 - Volume and YoY change

| Item | Detail |
|---|---|
| Mart | gold.exec_daily |
| Fields | `service_date`, `trips` |
| Aggregation | SUM(`trips`) for the selected month and for the same month one year earlier; YoY % = (SUM(`trips`) minus the prior-year sum) / the prior-year sum, a report calculation |
| Filter | date range control on `service_date`, two complete years |
| Chart type | KPI scorecard (Data Studio scorecard charts), one card for trips and one for YoY % |
| Decision answered | "Is volume up or down against last year, and by how much?" |

### Chart 2 - Seasonality by month and year

| Item | Detail |
|---|---|
| Mart | gold.exec_daily |
| Fields | `service_date`, `trips` |
| Aggregation | SUM(`trips`) grouped by month and by year derived from `service_date`; month and year are report calculations, not stored columns |
| Filter | date range control on `service_date`, all five years by default |
| Chart type | line chart (Data Studio line or time series), one line per year, month on the x-axis |
| Decision answered | "Which months carry the peak, so staffing and vehicle supply can follow?" |

### Chart 3 - Trips and average fare

| Item | Detail |
|---|---|
| Mart | gold.exec_daily |
| Fields | `service_date`, `trips`, `gross_fare` |
| Aggregation | SUM(`trips`) on the left axis; average fare = SUM(`gross_fare`) / SUM(`trips`) on the right axis, a report calculation from sums, never an average of daily averages |
| Filter | date range control on `service_date` |
| Chart type | combo chart, dual axis, both axes labelled: trips count on the left, USD per trip on the right |
| Decision answered | "Did gross fare per trip move with volume, or against it?" |

### Chart 4 - Anomalous days

| Item | Detail |
|---|---|
| Mart | gold.exec_daily |
| Fields | `service_date`, `trips` |
| Aggregation | daily SUM(`trips`); z-score = (that day's SUM(`trips`) minus the mean SUM(`trips`) for the same weekday) / the standard deviation for that weekday, a report calculation, not a stored column |
| Filter | date range control on `service_date` |
| Chart type | table, one row per date, sorted by absolute z-score |
| Decision answered | "Which single days broke the pattern enough to explain?" |

### Chart 5 - Weekday and weekend mix

| Item | Detail |
|---|---|
| Mart | gold.exec_daily |
| Fields | `service_date`, `trips` |
| Aggregation | weekday derived from `service_date`, a report calculation; mean trips per weekday = SUM(`trips`) / COUNT(DISTINCT `service_date`) for that weekday; weekend = Saturday and Sunday by pickup date |
| Filter | date range control on `service_date` |
| Chart type | bar chart, one bar per weekday, weekend bars marked |
| Decision answered | "Is the mix shifting (weekday vs weekend)?" |

### Chart 6 - Gross total for the period

| Item | Detail |
|---|---|
| Mart | gold.exec_daily |
| Fields | `service_date`, `gross_total` |
| Aggregation | SUM(`gross_total`) over the selected range; the mart's grain is the day, but this chart reports one period total |
| Filter | date range control on `service_date` |
| Chart type | scorecard, single value (Data Studio scorecard charts) |
| Decision answered | "What is the fare volume number the case study quotes?" |

## What this report cannot show

- Completed trips are not total demand. The marts hold accepted trips only, and silver rejected
  7,194,215 rows under the ordered rules (the frozen M-01 counter in evals/cases.psd1). Every chart
  here counts completed, accepted trips, so no chart is a demand figure.
- Zones 264 ("Unknown") and 265 ("N/A") are dropped at silver. The 3,527,294 rows they carry are
  counted, not silent: they sit in gold.reject_summary under the rule reject_unknown_zone_bucket,
  inside the 7,194,215 rejected rows above. No chart here recovers them.
- None of the above is a fault in the marts. Each follows from the source data and from the
  definition of an accepted trip, which the marts apply as specified.

## Sources

- Decision rows 1-6, in order: docs/specs/SPEC-executive-command-center.md, section "Decisions it
  must answer".
- Fields, spelling and grain: docs/model/dictionary.md, section gold.exec_daily.
- Product name: D9, docs/decisions.md, confirmed against the page cited above on 2026-12-04.
- Billing link: D29. Withheld record: D37. M-02a close: NOW.md.
