-- sql/gold/gold_zone_hour_profile.sql — the weekly shape of demand, one row per observed
-- (zone_id, day_of_week, hour_of_day).
-- day_of_week is silver's pickup_dayofweek (EXTRACT(DAYOFWEEK), 1 = Sunday) and hour_of_day is
-- silver's pickup_hour, both in America/New_York. Neither is re-derived from the raw timestamp.
-- Sparse by construction: GROUP BY yields only the combinations that carry trips. 260 x 7 x 24 =
-- 43,680 is a ceiling, not a target, and nothing here invents a zero row for an absent combination.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.gold.zone_hour_profile`
AS
SELECT
  d.zone_id,
  d.zone_name,
  d.borough,
  s.pickup_dayofweek AS day_of_week,
  s.pickup_hour AS hour_of_day,
  COUNT(*) AS trips,
  CAST(SUM(s.fare_amount) AS NUMERIC) AS gross_fare
FROM `fleetiq-analytics-2026.silver.yellow_trips_clean` AS s
JOIN `fleetiq-analytics-2026.gold.zone_dim` AS d
  ON s.pickup_location_id = d.zone_id
GROUP BY d.zone_id, d.zone_name, d.borough, s.pickup_dayofweek, s.pickup_hour;
