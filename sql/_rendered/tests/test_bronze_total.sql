SELECT COUNT(*) AS offending_rows FROM (
-- test: bronze total. Returns a row when the view does not match the five shards' metadata counts.
SELECT actual, expected
FROM (
  SELECT COUNT(*) AS actual, 279279726 AS expected
  FROM `fleetiq-analytics-2026.bronze.yellow_trips_all`
)
WHERE actual != expected
)