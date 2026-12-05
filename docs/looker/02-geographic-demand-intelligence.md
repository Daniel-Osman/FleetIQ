# 02 - Geographic demand intelligence

Spec: docs/specs/SPEC-geographic-demand-intelligence.md (provisional, screen-valued; dashboard 02 of
five).
Marts: gold.zone_daily, one row per (service_date, zone_id), partitioned by service_date and
clustered by zone_id; gold.zone_hour_profile, one row per (zone_id, day_of_week, hour_of_day) over
the whole range, not partitioned because it has no date.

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
2026-12-02: 8 fields for gold.zone_daily and 7 for gold.zone_hour_profile.

## Charts

### Chart 1 - Pickup concentration

| Item | Detail |
|---|---|
| Mart | gold.zone_daily |
| Fields | `service_date`, `zone_id`, `zone_name`, `centroid_lat`, `centroid_lng`, `trips` |
| Aggregation | SUM(`trips`) per `zone_id`; bubble size is that sum; `zone_name` is the label; `centroid_lat` and `centroid_lng` place the bubble |
| Filter | date range control on `service_date` |
| Chart type | bubble map on the latitude/longitude pair (Data Studio geo chart, bubble style) |
| Decision answered | "Where do pickups concentrate, and how concentrated?" |

### Chart 2 - Borough share by month

| Item | Detail |
|---|---|
| Mart | gold.zone_daily |
| Fields | `service_date`, `borough`, `trips` |
| Aggregation | SUM(`trips`) by `borough` and by month derived from `service_date`, a report calculation; share % = that borough's SUM(`trips`) / SUM(`trips`) over all boroughs, a report calculation |
| Filter | date range control on `service_date` |
| Chart type | stacked bar by month with share % labels (Data Studio bar chart) |
| Decision answered | "Which boroughs carry what share, and is that stable by month?" |

### Chart 3 - Hour by weekday

| Item | Detail |
|---|---|
| Mart | gold.zone_hour_profile |
| Fields | `zone_id`, `borough`, `day_of_week`, `hour_of_day`, `trips` |
| Aggregation | SUM(`trips`) per `day_of_week` and `hour_of_day` cell, summed over the whole date range; the cell value is that sum |
| Filter | `zone_id` filter, or `borough` filter; no date control exists, because the mart has no date column |
| Chart type | heatmap, 7 rows (weekday) by 24 columns (hour) |
| Decision answered | "Which zone-hours are the operational peaks?" |

### Chart 4 - Fastest-growing zones

| Item | Detail |
|---|---|
| Mart | gold.zone_daily |
| Fields | `service_date`, `zone_id`, `zone_name`, `trips` |
| Aggregation | SUM(`trips`) per `zone_id` per year, year derived from `service_date`, a report calculation; YoY % = (this year's sum minus last year's sum) / last year's sum, a report calculation; the volume floor applies to SUM(`trips`) per `zone_id` over the selected range, as a report parameter |
| Filter | date range control on `service_date`, plus the volume floor report parameter |
| Chart type | ranked table, sorted by YoY %, with `zone_name` shown |
| Decision answered | "Which zones grew fastest year over year, among zones above a volume floor?" |

### Chart 5 - Busy but low-earning zones

| Item | Detail |
|---|---|
| Mart | gold.zone_daily |
| Fields | `service_date`, `zone_id`, `zone_name`, `trips`, `gross_fare` |
| Aggregation | X = SUM(`trips`) per `zone_id`; Y = SUM(`gross_fare`) / SUM(`trips`) per `zone_id`, a report calculation from sums, never an average of daily averages; one point per zone |
| Filter | date range control on `service_date` |
| Chart type | scatter chart, trips on the x-axis and USD per trip on the y-axis |
| Decision answered | "Which zones look busy but earn little, i.e. short-hop clusters?" |

### Chart 6 - Zone peak hour vs the city

| Item | Detail |
|---|---|
| Mart | gold.zone_hour_profile |
| Fields | `zone_id`, `zone_name`, `day_of_week`, `hour_of_day`, `trips` |
| Aggregation | SUM(`trips`) per `hour_of_day` for the selected `zone_id`, beside SUM(`trips`) per `hour_of_day` over all zones for the city baseline |
| Filter | `zone_id` filter, one zone selected |
| Chart type | two-series line chart, hour of day on the x-axis, the selected zone against the city baseline; the city baseline is a second data source, the same mart with no zone filter, blended into the chart at canvas time, and that blend is unverified because no canvas exists |
| Decision answered | "Is a zone's peak hour different from the city's?" |

## What this report cannot show

- Completed trips are not total demand. The marts hold accepted trips only, and silver rejected
  7,194,215 rows under the ordered rules (the frozen M-01 counter in evals/cases.psd1). Every chart
  here counts completed, accepted pickups, so no chart is a demand figure.
- Pickup side only, with no dropoff zone. gold.zone_daily has no destination column, so a trip counts
  once, in the zone where it started, and never in the zone where it ended. A zone with many arrivals
  and few departures looks quiet here.
- Zones 264 ("Unknown") and 265 ("N/A") are dropped at silver. The 3,527,294 rows they carry are
  counted, not silent: they sit in gold.reject_summary under the rule reject_unknown_zone_bucket,
  inside the 7,194,215 rejected rows above. The map therefore understates the outer-borough fringe.
- gold.zone_hour_profile carries no date column, so its hour charts cannot be sliced by month. It is
  the whole range summed, and it cannot be split back by date; charts 3 and 6 show all five years at
  once.
- gold.zone_hour_profile is sparse: only observed combinations exist, 42,173 of 43,680 possible, and
  no zero row is invented. A blank heatmap cell is an unobserved combination, not a measured zero.
- The map plots zone centroids from centroid_lat and centroid_lng, not polygons, so a large or fringe
  zone is drawn as one point and its area is understated. The connector's polygon path stays
  unverified by the build spec.
- None of the above is a fault in the marts. Each follows from the source data and from the
  definition of an accepted trip, which the marts apply as specified.

## Sources

- Decision rows 1-6, in order: docs/specs/SPEC-geographic-demand-intelligence.md, section "Decisions
  it must answer".
- Fields, spelling and grain: docs/model/dictionary.md, sections gold.zone_daily and
  gold.zone_hour_profile.
- Product name: D9, docs/decisions.md, confirmed against the page cited above on 2026-12-04.
- Billing link: D29. Withheld record: D37. M-02a close: NOW.md.
