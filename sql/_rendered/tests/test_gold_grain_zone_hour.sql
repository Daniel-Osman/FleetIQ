SELECT COUNT(*) AS offending_rows FROM (
-- test: gold.zone_hour_profile is one row per (zone_id, day_of_week, hour_of_day), the day is a
-- DAYOFWEEK (1 = Sunday, so 1-7) and the hour is 0-23. The profile is sparse by design: no test
-- here demands a zero-filled grid. What it must not do is repeat a key, carry an impossible day or
-- hour, or be empty - an empty profile would satisfy every assertion above by having no rows, so
-- that case returns a row of its own and cannot pass quietly.
WITH dups AS (
  SELECT zone_id, day_of_week, hour_of_day, COUNT(*) AS rows_for_key
  FROM `fleetiq-analytics-2026.gold.zone_hour_profile`
  GROUP BY zone_id, day_of_week, hour_of_day
  HAVING COUNT(*) > 1
),
bad_range AS (
  SELECT zone_id, day_of_week, hour_of_day
  FROM `fleetiq-analytics-2026.gold.zone_hour_profile`
  WHERE day_of_week IS NULL
     OR hour_of_day IS NULL
     OR day_of_week NOT BETWEEN 1 AND 7
     OR hour_of_day NOT BETWEEN 0 AND 23
)
SELECT 'duplicate_key' AS problem, zone_id, day_of_week, hour_of_day, rows_for_key
FROM dups
UNION ALL
SELECT 'key_out_of_range', zone_id, day_of_week, hour_of_day, 1
FROM bad_range
UNION ALL
SELECT 'empty_profile', '<none>', CAST(NULL AS INT64), CAST(NULL AS INT64), 0
FROM (SELECT COUNT(*) AS n FROM `fleetiq-analytics-2026.gold.zone_hour_profile`) AS c
WHERE c.n = 0
)