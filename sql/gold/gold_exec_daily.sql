-- sql/gold/gold_exec_daily.sql — one row per service_date: the executive grain.
-- service_date is silver's (DATE(pickup_datetime, 'America/New_York')), never re-derived here. Silver
-- accepts on a UTC window, so a 2018-01-01 00:30+00 pickup has service date 2017-12-31 in New York,
-- and a date taken from the raw timestamp would put it on the wrong day.
-- Averages divide the sums, never the row means, so a coarser grain can re-divide: the pinned
-- arithmetic is avg_fare = ROUND(gross_fare/trips, 2), avg_distance_mi = ROUND(distance_sum/trips, 3)
-- in miles, avg_duration_min = ROUND(duration_sum/60000000/trips, 2) - microseconds to minutes.
-- NUMERIC for the money and every average: each sum is cast once, at the sum, never per row, so the
-- division and the ROUND happen in exact decimal rather than on a float.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.gold.exec_daily`
PARTITION BY service_date
AS
WITH daily AS (
  SELECT
    service_date,
    COUNT(*) AS trips,
    SUM(fare_amount) AS fare_sum,
    SUM(total_amount) AS total_sum,
    SUM(trip_distance) AS distance_sum,
    SUM(TIMESTAMP_DIFF(dropoff_datetime, pickup_datetime, MICROSECOND)) AS duration_sum
  FROM `fleetiq-analytics-2026.silver.yellow_trips_clean`
  GROUP BY service_date
)
SELECT
  service_date,
  trips,
  CAST(fare_sum AS NUMERIC) AS gross_fare,
  CAST(total_sum AS NUMERIC) AS gross_total,
  ROUND(CAST(fare_sum AS NUMERIC) / trips, 2) AS avg_fare,
  ROUND(CAST(distance_sum AS NUMERIC) / trips, 3) AS avg_distance_mi,
  ROUND(CAST(duration_sum AS NUMERIC) / 60000000 / trips, 2) AS avg_duration_min,
  distance_sum,
  duration_sum
FROM daily;
