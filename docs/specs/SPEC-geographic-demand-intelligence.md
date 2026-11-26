status: generated from docs/product/source/2026-11-19-fleetiq-enterprise-data-intelligence.md on 2026-11-21
status: provisional — screen-valued, waits for design approval

# SPEC — geographic-demand-intelligence

## Objective

Dashboard 02 of five. "Map trips by pickup zone, hour, borough, and weekday using BigQuery GIS
and Data Studio geographic charts" (source material §4). Decision: "Which zones have the strongest observed
pickup activity?" — stated as observed, because completed trips are not total demand (source material §5).

Provisional until the screens are approved.

## Mart contract

`gold.zone_daily` — one row per (service_date, pickup zone), partitioned by `service_date`:

| Column | Type | Meaning |
|---|---|---|
| `service_date` | DATE | pickup date |
| `zone_id` | STRING | `taxi_zone_geom.zone_id` |
| `zone_name` | STRING | joined from `taxi_zone_geom` |
| `borough` | STRING | joined from `taxi_zone_geom` |
| `trips` | INT64 | pickups in that zone that date |
| `gross_fare` | NUMERIC | fare sum |
| `centroid_lat` | FLOAT64 | `ST_Y(ST_CENTROID(zone_geom))` |
| `centroid_lng` | FLOAT64 | `ST_X(ST_CENTROID(zone_geom))` |

`gold.zone_hour_profile` — one row per (zone, weekday, hour) over the whole range; 43,680 rows
max, not partitioned, because it has no date to partition on:

| Column | Type | Meaning |
|---|---|---|
| `zone_id`, `zone_name`, `borough` | STRING | dimension |
| `day_of_week` | INT64 | 1 = Sunday … 7 = Saturday (`EXTRACT(DAYOFWEEK)`) |
| `hour_of_day` | INT64 | 0–23, America/New_York |
| `trips` | INT64 | pickups |
| `gross_fare` | NUMERIC | fare sum |

Geography ships as centroid lat/long plus zone name, not as a `GEOGRAPHY` column: the report
needs a bubble/heat map that works with the built-in chart, and a polygon field is a connector
question the build spec records as unverified.

## Decisions it must answer

| # | Decision | Chart | Grain |
|---|---|---|---|
| 1 | Where do pickups concentrate, and how concentrated? | bubble map by centroid, size = trips | zone |
| 2 | Which boroughs carry what share, and is that stable by month? | bar + share % | borough, month |
| 3 | Which zone-hours are the operational peaks? | heatmap hour × weekday | hour, weekday |
| 4 | Which zones grew fastest year over year, among zones above a volume floor? | ranked table with YoY % | zone, year |
| 5 | Which zones look busy but earn little, i.e. short-hop clusters? | scatter trips vs avg fare | zone |
| 6 | Is a zone's peak hour different from the city's? | small multiples / filter by zone | zone, hour |

## Success criteria

- `SUM(gold.zone_daily.trips)` equals `SUM(gold.exec_daily.trips)` for the same range.
- Every zone id in the marts exists in `taxi_zone_geom` (test returns 0 rows).
- Zone 264/265 ("Unknown"/"N/A") is excluded and the exclusion is counted, not silent.
- The build spec names the map type and what the reader must do when the connector will not draw
  polygons.

## Open questions

- Zone 264 ("Unknown") and 265 ("N/A") are dropped at silver; the map therefore understates the
  outer-borough fringe. Open: show them as an "unknown" bucket in a table, not on the map?
- Cell size for the heatmap: 24 hours × 7 days is readable; per-zone small multiples may not be.
