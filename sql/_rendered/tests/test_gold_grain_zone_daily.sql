SELECT COUNT(*) AS offending_rows FROM (
-- test: gold.zone_daily is one row per (service_date, zone_id), and both key parts are present.
-- A repeated key means a fan-out: the same trip counted twice, and every SUM over the table wrong.
-- A null or empty key part means a row no consumer can join.
WITH dups AS (
  SELECT service_date, zone_id, COUNT(*) AS rows_for_key
  FROM `fleetiq-analytics-2026.gold.zone_daily`
  GROUP BY service_date, zone_id
  HAVING COUNT(*) > 1
),
bad_key AS (
  SELECT service_date, zone_id
  FROM `fleetiq-analytics-2026.gold.zone_daily`
  WHERE service_date IS NULL
     OR zone_id IS NULL
     OR TRIM(zone_id) = ''
)
SELECT 'duplicate_key' AS problem, CAST(service_date AS STRING) AS service_date, zone_id, rows_for_key
FROM dups
UNION ALL
SELECT 'null_or_empty_key', CAST(service_date AS STRING), IFNULL(zone_id, '<null>'), 1
FROM bad_key
)