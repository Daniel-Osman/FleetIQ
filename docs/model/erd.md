# Model - entity relationships in `gold`

M-02a, step M8. Read this with `docs/model/dictionary.md`, which defines every column. The four
`gold` tables are the whole model today: three derived from `silver.yellow_trips_clean`, one from
the public zone geometry. Nothing in `gold` is a view, and no mart reads another mart except through
`zone_dim`.

Measured 2026-12-02 from `bq show --format=json --project_id=fleetiq-analytics-2026 <table>`; the row
counts here are that readback, not an estimate.

## Diagram

```mermaid
erDiagram
    SILVER_YELLOW_TRIPS_CLEAN ||--o{ GOLD_EXEC_DAILY : "GROUP BY service_date"
    SILVER_YELLOW_TRIPS_CLEAN ||--o{ GOLD_ZONE_DAILY : "GROUP BY service_date, pickup_location_id"
    SILVER_YELLOW_TRIPS_CLEAN ||--o{ GOLD_ZONE_HOUR_PROFILE : "GROUP BY zone, dayofweek, hour"
    TAXI_ZONE_GEOM ||--|| GOLD_ZONE_DIM : "union parts, centroid per zone_id"
    GOLD_ZONE_DIM ||--o{ GOLD_ZONE_DAILY : "JOIN ON zone_id"
    GOLD_ZONE_DIM ||--o{ GOLD_ZONE_HOUR_PROFILE : "JOIN ON zone_id"
    GOLD_EXEC_DAILY ||..o{ GOLD_ZONE_DAILY : "reconciles per service_date"

    SILVER_YELLOW_TRIPS_CLEAN {
        date service_date
        string pickup_location_id
        int64 pickup_dayofweek
        int64 pickup_hour
        numeric fare_amount
        numeric total_amount
    }
    TAXI_ZONE_GEOM {
        string zone_id
        string zone_name
        string borough
        geography zone_geom
    }
    GOLD_ZONE_DIM {
        string zone_id PK
        string zone_name
        string borough
        float64 centroid_lat
        float64 centroid_lng
    }
    GOLD_EXEC_DAILY {
        date service_date PK
        int64 trips
        numeric gross_fare
        numeric gross_total
        numeric avg_fare
        numeric avg_distance_mi
        numeric avg_duration_min
        numeric distance_sum
        int64 duration_sum
    }
    GOLD_ZONE_DAILY {
        date service_date PK
        string zone_id PK
        string zone_name
        string borough
        int64 trips
        numeric gross_fare
        float64 centroid_lat
        float64 centroid_lng
    }
    GOLD_ZONE_HOUR_PROFILE {
        string zone_id PK
        int64 day_of_week PK
        int64 hour_of_day PK
        string zone_name
        string borough
        int64 trips
        numeric gross_fare
    }
```

`PK` marks the declared grain, not an enforced constraint: BigQuery has no primary key. Each grain
is proved by a test that returns the offending rows; those tests are listed under Invariants.

## Tables and grain

| Table | Grain, one row per | Rows 2026-12-02 | Partition | Cluster | Built by |
|---|---|---|---|---|---|
| `gold.zone_dim` | `zone_id` | 260 | none | none | `sql/gold/gold_zone_dim.sql` |
| `gold.exec_daily` | `service_date` | 1,797 | `service_date`, DAY | none | `sql/gold/gold_exec_daily.sql` |
| `gold.zone_daily` | `(service_date, zone_id)` | 402,813 | `service_date`, DAY | `zone_id` | `sql/gold/gold_zone_daily.sql` |
| `gold.zone_hour_profile` | `(zone_id, day_of_week, hour_of_day)` | 42,173 | none | none | `sql/gold/gold_zone_hour_profile.sql` |

`zone_dim` builds first. Both zone marts join it, so a build order that puts either one first fails
on a missing table instead of landing a mart with no zone attributes.

## Relationships

- **`zone_dim` 1:N `zone_daily`** on `zone_id`. Inner join. Silver already rejects a pickup whose
  zone is absent from the dimension (`reject_null_zone`, 1,741 rows), so a row lost in this join is a
  lost trip, not a missing attribute - and the reconcile test would catch it.
- **`zone_dim` 1:N `zone_hour_profile`** on `zone_id`, same inner join and the same reasoning.
- **`exec_daily` and `zone_daily` are siblings, not parent and child.** Both aggregate
  `silver.yellow_trips_clean`; neither reads the other. They must reconcile for every date, and
  `test_gold_reconcile_exec_zone.sql` holds that. Deriving `exec_daily` from `zone_daily` would have
  made the check circular.
- **`zone_hour_profile` aggregates to `zone_daily`** per `zone_id` over the whole range, because it
  drops the date. It cannot be joined back per date; it answers the recurring weekly shape, not a
  dated total. `test_gold_reconcile_zone_hour.sql` holds the totals.
- **No foreign key from any mart to `taxi_zone_geom`.** That table feeds `zone_dim` only, so a change
  there reaches the marts only through a rebuild of `zone_dim`.

## Invariants (proved, not asserted)

| Invariant | Test |
|---|---|
| `zone_dim` is 260 rows and its ids are set-equal, both ways, to `SELECT DISTINCT zone_id FROM taxi_zone_geom` | `sql/tests/test_gold_keys.sql` |
| `(service_date, zone_id)` unique and non-null; `(zone_id, day_of_week, hour_of_day)` unique, day 1-7, hour 0-23 | `test_gold_grain_zone_daily.sql`, `test_gold_grain_zone_hour.sql` |
| Both mart grains match one independent pass over silver, both directions | `test_gold_oracle.sql` |
| Per date, `SUM(trips)` and `SUM(gross_fare)` agree between `zone_daily` and `exec_daily` | `test_gold_reconcile_exec_zone.sql` |
| Per zone, `SUM(trips)` and `SUM(gross_fare)` agree between `zone_hour_profile` and `zone_daily` | `test_gold_reconcile_zone_hour.sql` |
| `SUM(exec_daily.trips)` = 272,085,511 = silver rows; 1,797 days = silver's distinct dates | `sql/evals/gold_trips_total.sql`, `gold_exec_daily_days.sql` |

## Consumers

- `gold.exec_daily` - dashboard 01, `docs/specs/SPEC-executive-command-center.md`.
- `gold.zone_daily`, `gold.zone_hour_profile`, `gold.zone_dim` - dashboard 02,
  `docs/specs/SPEC-geographic-demand-intelligence.md`.
- `gold.build_facts` and `gold.reject_summary` predate these marts and are not part of this model:
  they carry build counters and reject counts.
- No consumer exists outside M-02a yet. M-02c owns the report definitions.

## What this model deliberately does not hold

- No `GEOGRAPHY` column. Geography ships as centroid lat/long, per the geographic spec.
- No zero-filled `(zone, weekday, hour)` grid. `zone_hour_profile` is sparse: 42,173 of a 43,680
  ceiling is the observed set.
- No month, week or year-to-date grain. `exec_daily` keeps the day; coarser grains divide its sums.
- No totals row and no `unknown` zone bucket. Zones 264 and 265 are rejected and counted at silver.