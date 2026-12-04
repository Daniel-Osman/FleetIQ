SELECT COUNT(*) AS offending_rows FROM (
-- test: the weekly profile and the daily mart are the same trips, cut differently. Summing
-- zone_hour_profile over day and hour must reproduce zone_daily per zone_id - trips and fare - and
-- a zone present in one side only is a failure in both directions. A zone that loses its hours and
-- a zone that gains invented hours both fail here. Money is NUMERIC on both sides, summed exactly.
WITH h AS (
  SELECT zone_id, SUM(trips) AS trips, SUM(gross_fare) AS gross_fare
  FROM `fleetiq-analytics-2026.gold.zone_hour_profile`
  GROUP BY zone_id
),
d AS (
  SELECT zone_id, SUM(trips) AS trips, SUM(gross_fare) AS gross_fare
  FROM `fleetiq-analytics-2026.gold.zone_daily`
  GROUP BY zone_id
)
SELECT
  CASE
    WHEN d.zone_id IS NULL THEN 'zone_missing_from_daily'
    WHEN h.zone_id IS NULL THEN 'zone_missing_from_hour'
    ELSE 'value_differs'
  END AS problem,
  COALESCE(h.zone_id, d.zone_id) AS zone_id,
  h.trips AS hour_trips,
  d.trips AS daily_trips,
  h.gross_fare AS hour_fare,
  d.gross_fare AS daily_fare
FROM h
FULL OUTER JOIN d ON h.zone_id = d.zone_id
WHERE d.zone_id IS NULL
   OR h.zone_id IS NULL
   OR h.trips != d.trips
   OR h.gross_fare != d.gross_fare
)