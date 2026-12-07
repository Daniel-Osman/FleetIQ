-- test: the forecast calendar is exactly the frozen one, both horizons, both directions.
-- Expected pairs are built by UNION ALL of the two date ranges and compared with EXCEPT both
-- ways, so a shifted date (one missing and one extra), a dropped date and a duplicate all fail.
WITH expected AS (
  SELECT 'eval' AS model_version, d AS forecast_date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-09-09', DATE '2022-12-01')) AS d
  UNION ALL
  SELECT 'live' AS model_version, d AS forecast_date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-12-02', DATE '2022-12-15')) AS d
),
actual AS (
  SELECT model_version, forecast_date
  FROM `fleetiq-analytics-2026.gold.forecast_daily`
),
missing AS (
  SELECT * FROM expected
  EXCEPT DISTINCT
  SELECT * FROM actual
),
extra AS (
  SELECT * FROM actual
  EXCEPT DISTINCT
  SELECT * FROM expected
),
duplicates AS (
  SELECT model_version, forecast_date, COUNT(*) AS n
  FROM actual
  GROUP BY model_version, forecast_date
  HAVING COUNT(*) > 1
)
SELECT 'missing_pair' AS problem,
       CONCAT(model_version, ' ', CAST(forecast_date AS STRING)) AS detail
FROM missing
UNION ALL
SELECT 'unexpected_pair', CONCAT(model_version, ' ', CAST(forecast_date AS STRING))
FROM extra
UNION ALL
SELECT 'duplicate_pair', CONCAT(model_version, ' ', CAST(forecast_date AS STRING), ' rows=', CAST(n AS STRING))
FROM duplicates
