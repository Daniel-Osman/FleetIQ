SELECT COUNT(*) AS offending_rows FROM (
-- test: the independent oracle. Silver is the only witness that can refute a mart, because the
-- marts can agree with each other and both be wrong. One submission, one pass over silver:
-- GROUPING SETS yields the date grain and the (date, zone) grain from the same scan.
-- Compared two-way at both grains: a mart row the oracle does not produce, an oracle row the mart
-- does not carry, and any differing trip count or fare. Money is NUMERIC on both sides.
-- service_date is silver's own, never re-derived here: silver accepts on a UTC window, so a
-- 2018-01-01 00:30+00 pickup belongs to 2017-12-31 and the date set comes from the data.
WITH oracle AS (
  SELECT
    service_date,
    pickup_location_id AS zone_id,
    GROUPING(pickup_location_id) AS is_exec,
    COUNT(*) AS trips,
    CAST(SUM(fare_amount) AS NUMERIC) AS gross_fare
  FROM `fleetiq-analytics-2026.silver.yellow_trips_clean`
  GROUP BY GROUPING SETS ((service_date), (service_date, pickup_location_id))
),
mart AS (
  SELECT service_date, CAST(NULL AS STRING) AS zone_id, 1 AS is_exec, trips, gross_fare
  FROM `fleetiq-analytics-2026.gold.exec_daily`
  UNION ALL
  SELECT service_date, zone_id, 0 AS is_exec, trips, gross_fare
  FROM `fleetiq-analytics-2026.gold.zone_daily`
),
both_sides AS (
  SELECT
    IF(COALESCE(o.is_exec, m.is_exec) = 1, 'exec_daily', 'zone_daily') AS grain,
    COALESCE(o.service_date, m.service_date) AS service_date,
    COALESCE(o.zone_id, m.zone_id) AS zone_id,
    o.trips AS oracle_trips,
    m.trips AS mart_trips,
    o.gross_fare AS oracle_fare,
    m.gross_fare AS mart_fare
  FROM oracle AS o
  FULL OUTER JOIN mart AS m
    ON o.service_date = m.service_date
   AND o.is_exec = m.is_exec
   AND IFNULL(o.zone_id, '') = IFNULL(m.zone_id, '')
)
SELECT
  CASE
    WHEN oracle_trips IS NULL THEN 'mart_extra_row'
    WHEN mart_trips IS NULL THEN 'mart_missing_row'
    ELSE 'value_differs'
  END AS problem,
  grain,
  service_date,
  zone_id,
  oracle_trips,
  mart_trips,
  oracle_fare,
  mart_fare
FROM both_sides
WHERE oracle_trips IS NULL
   OR mart_trips IS NULL
   OR oracle_trips != mart_trips
   OR oracle_fare != mart_fare
)