-- silver_classify_body.sql — THE classification definition. There is no second copy of these
-- CASE arms anywhere in the repo.
--
-- build.ps1 renders this file twice, substituting the two placeholders:
--   silver.yellow_trips_classified  over fleetiq-analytics-2026.bronze.yellow_trips_all
--   bench.fixture_classified        over fleetiq-analytics-2026.bench.rule_fixture
-- The fixture table carries the same column names, so the rendered SQL differs only in those two
-- strings. Tests read the rendered output, never the rule list.
--
-- Rule order is fixed, first match wins: timestamp -> missing dropoff -> unknown-zone bucket
-- (264/265, absent from the dimension, so this precedes the not-in-dimension test) -> null/unknown
-- zone -> negative fare -> null fare -> zero distance. NULL means accepted.
-- The timestamp rule compares MICROSECOND, not SECOND: SECOND truncates the fraction, so a trip of
-- 6 h 00 m 00.5 s read as 21600 and passed. The boundary is "over six hours", so exactly 21,600
-- seconds is accepted and one microsecond more is rejected.
-- The dimension is de-duplicated: taxi_zone_geom holds 263 rows for 260 zone ids (103 appears 3x,
-- 56 appears 2x, attributes identical), which fanned 22,343 trips out into extra rows (D14).
CREATE OR REPLACE VIEW `fleetiq-analytics-2026.silver.yellow_trips_classified` AS
SELECT
  t.source_year,
  t.pickup_datetime,
  t.dropoff_datetime,
  DATE(t.pickup_datetime, 'America/New_York') AS service_date,
  EXTRACT(HOUR FROM t.pickup_datetime AT TIME ZONE 'America/New_York') AS pickup_hour,
  EXTRACT(DAYOFWEEK FROM t.pickup_datetime AT TIME ZONE 'America/New_York') AS pickup_dayofweek,
  t.passenger_count,
  t.trip_distance,
  t.fare_amount,
  t.total_amount,
  t.tip_amount,
  t.pickup_location_id,
  t.dropoff_location_id,
  z.zone_name,
  z.borough,
  CASE
    WHEN t.pickup_datetime IS NULL
      OR t.pickup_datetime < TIMESTAMP '2018-01-01 00:00:00+00'
      OR t.pickup_datetime >= TIMESTAMP '2023-01-01 00:00:00+00'
      OR t.dropoff_datetime < t.pickup_datetime
      OR TIMESTAMP_DIFF(t.dropoff_datetime, t.pickup_datetime, MICROSECOND) > 21600000000
      THEN 'reject_out_of_range_timestamp'
    WHEN t.dropoff_datetime IS NULL THEN 'reject_missing_dropoff'
    WHEN t.pickup_location_id IN ('264','265') THEN 'reject_unknown_zone_bucket'
    WHEN t.pickup_location_id IS NULL OR TRIM(t.pickup_location_id) = '' OR z.zone_id IS NULL
      THEN 'reject_null_zone'
    WHEN t.fare_amount < 0 OR t.total_amount < 0 THEN 'reject_negative_fare'
    WHEN t.fare_amount IS NULL OR t.total_amount IS NULL THEN 'reject_null_fare'
    WHEN t.trip_distance <= 0 OR t.trip_distance IS NULL THEN 'reject_zero_distance'
  END AS reject_rule
FROM `fleetiq-analytics-2026.bronze.yellow_trips_all` AS t
LEFT JOIN (
  SELECT DISTINCT zone_id, zone_name, borough
  FROM `bigquery-public-data.new_york_taxi_trips.taxi_zone_geom`
) AS z
  ON t.pickup_location_id = z.zone_id;
