# Data dictionary - `gold` marts (M-02a)

Verified 2026-12-02 against the live schema, not from memory:

```
bq show --format=json --project_id=fleetiq-analytics-2026 gold.zone_dim
bq show --format=json --project_id=fleetiq-analytics-2026 gold.exec_daily
bq show --format=json --project_id=fleetiq-analytics-2026 gold.zone_daily
bq show --format=json --project_id=fleetiq-analytics-2026 gold.zone_hour_profile
```

That readback returned 5, 9, 8 and 7 fields. This file lists exactly those fields, in schema order,
and the parity check at the bottom proves it in both directions: a field in the schema but missing
here, or here but missing from the schema, fails. Row counts are the same readback.

## Conventions

- Every field is `NULLABLE`; `bq show` prints an empty mode for that. No `NOT NULL` is declared, so
  non-null keys are a tested property, not a schema rule (`sql/tests/test_gold_keys.sql`).
- Type names are BigQuery's. `bq show` prints `FLOAT` for `FLOAT64` and `INTEGER` for `INT64`; this
  file uses `FLOAT64` and `INT64`. `NUMERIC` is `NUMERIC(38,9)`, exact decimal, never a float.
- Money is USD, nominal as published by NYC TLC. No deflator and no rounding beyond what each column
  states.
- `service_date`, `day_of_week` and `hour_of_day` are New York local time. They are silver's columns,
  reused, never re-derived from `pickup_datetime` (silver accepts on a UTC window, so a
  `2018-01-01 00:30+00` pickup belongs to `2017-12-31`).
- Durations are microseconds as an integer sum, and minutes as an average. There is no timestamp
  column in `gold`.
- Grain means one row per key combination. It is enforced by tests that return offending rows.

## `gold.zone_dim`

Grain: `zone_id`. **260 rows**, 12,454 bytes. Not partitioned, not clustered. Source
`bigquery-public-data.new_york_taxi_trips.taxi_zone_geom` (263 rows).

| Field | Type | Unit | Definition |
|---|---|---|---|
| `zone_id` | STRING | TLC zone id | Zone identity as published, `'1'`-`'263'` style decimals held as text. Unique. Kept as STRING because silver's `pickup_location_id` is STRING; an INT64 cast would break every join. |
| `zone_name` | STRING | - | Zone label from `taxi_zone_geom`. Identical across every part of a multi-part zone (guarded at build). |
| `borough` | STRING | - | Borough label as published. Same guard as `zone_name`. |
| `centroid_lat` | FLOAT64 | degrees, WGS84 | `ST_Y(ST_CENTROID(ST_UNION_AGG(zone_geom)))` per `zone_id`. Degrees north. |
| `centroid_lng` | FLOAT64 | degrees, WGS84 | `ST_X` of the same centroid. Degrees east, negative west of Greenwich. |

Two ids carry several rows in the source with different polygons and identical name and borough
(103 has 3 parts, 56 has 2). The parts are unioned before the centroid, so the point describes the
whole zone. A zone id whose name or borough differs between rows fails the build instead of picking a
row (`docs/decisions.md` D34).

## `gold.exec_daily`

Grain: `service_date`. **1,797 rows**, 215,640 bytes. Partitioned by `service_date`, DAY. Source
`silver.yellow_trips_clean`.

| Field | Type | Unit | Definition |
|---|---|---|---|
| `service_date` | DATE | date, America/New_York | Pickup date, `DATE(pickup_datetime, 'America/New_York')` as computed at silver. Unique. |
| `trips` | INT64 | trips | `COUNT(*)` of accepted silver rows for that date. The executive trip count. |
| `gross_fare` | NUMERIC | USD | `SUM(fare_amount)`, cast to NUMERIC once at the sum. Metered fare only. |
| `gross_total` | NUMERIC | USD | `SUM(total_amount)`: the all-in amount as published, including fare plus extras, taxes, tolls and tip. |
| `avg_fare` | NUMERIC | USD | `ROUND(gross_fare / trips, 2)`. Divides the sum, not an average of averages. |
| `avg_distance_mi` | NUMERIC | miles | `ROUND(distance_sum / trips, 3)`. |
| `avg_duration_min` | NUMERIC | minutes | `ROUND(duration_sum / 60000000 / trips, 2)`: microseconds to minutes, then divided by trips. |
| `distance_sum` | NUMERIC | miles | `SUM(trip_distance)`. Kept so a coarser grain divides a sum instead of averaging means. |
| `duration_sum` | INT64 | microseconds | `SUM(TIMESTAMP_DIFF(dropoff_datetime, pickup_datetime, MICROSECOND))`. Kept for the same reason. |

Re-aggregation: sum `trips`, `gross_fare`, `gross_total`, `distance_sum` and `duration_sum` over any
date range, then divide. Averaging `avg_fare` across days gives a different, wrong number.

## `gold.zone_daily`

Grain: `(service_date, zone_id)`. **402,813 rows**, 32,001,965 bytes. Partitioned by `service_date`,
DAY; clustered by `zone_id`. Source `silver.yellow_trips_clean` joined to `gold.zone_dim` on
`pickup_location_id = zone_id`.

| Field | Type | Unit | Definition |
|---|---|---|---|
| `service_date` | DATE | date, America/New_York | Pickup date, from silver. Part of the key. |
| `zone_id` | STRING | TLC zone id | Pickup zone, from silver's `pickup_location_id`. Part of the key. |
| `zone_name` | STRING | - | From `gold.zone_dim` for that `zone_id`. |
| `borough` | STRING | - | From `gold.zone_dim` for that `zone_id`. |
| `trips` | INT64 | trips | `COUNT(*)` of accepted pickups for that date and zone. |
| `gross_fare` | NUMERIC | USD | `SUM(fare_amount)` for that date and zone, cast once at the sum. |
| `centroid_lat` | FLOAT64 | degrees, WGS84 | From `gold.zone_dim`. Repeated per row for report convenience; not a new measurement. |
| `centroid_lng` | FLOAT64 | degrees, WGS84 | From `gold.zone_dim`. Same caveat. |

Pickup side only. There is no dropoff zone column, so a trip counts once, in the zone it started.

## `gold.zone_hour_profile`

Grain: `(zone_id, day_of_week, hour_of_day)`. **42,173 rows**, 3,022,639 bytes; the ceiling is
260 x 7 x 24 = 43,680. Sparse: only observed combinations exist, and no zero row is invented. Not
partitioned, not clustered, because it carries no date. Source `silver.yellow_trips_clean` joined to
`gold.zone_dim`.

| Field | Type | Unit | Definition |
|---|---|---|---|
| `zone_id` | STRING | TLC zone id | Pickup zone. Part of the key. |
| `zone_name` | STRING | - | From `gold.zone_dim`. |
| `borough` | STRING | - | From `gold.zone_dim`. |
| `day_of_week` | INT64 | 1-7 | `EXTRACT(DAYOFWEEK)`: 1 = Sunday, 7 = Saturday, New York local. Part of the key. |
| `hour_of_day` | INT64 | 0-23 | `EXTRACT(HOUR)` in New York local. Part of the key. |
| `trips` | INT64 | trips | `COUNT(*)` over the whole date range for that zone, weekday and hour. |
| `gross_fare` | NUMERIC | USD | `SUM(fare_amount)` over the same set. |

Re-aggregation: per `zone_id`, the sum of `trips` and `gross_fare` equals the same sums in
`gold.zone_daily`, across all dates. It cannot be split back by date.

## Schema parity

Readback and this file agree field for field, both ways:

| Table | Schema fields | Fields listed here |
|---|---|---|
| `gold.zone_dim` | 5 | 5 |
| `gold.exec_daily` | 9 | 9 |
| `gold.zone_daily` | 8 | 8 |
| `gold.zone_hour_profile` | 7 | 7 |

The check compares `bq show --format=json` field names against the table rows in this file, in both
directions, and fails on any difference. It lives in the M-02a gate run record; re-run it after any
schema change.