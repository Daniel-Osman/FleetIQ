-- eval: every day of the frozen 84-day holdout has an eval row with a positive actual.
-- A missing date, a NULL actual or a non-positive actual all count here, so a zero-denominator
-- MAPE cannot pass and a dropped date cannot be replaced by a later one. Expected 0.
WITH expected AS (
  SELECT d AS forecast_date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-09-09', DATE '2022-12-01')) AS d
)
SELECT CAST(COUNT(*) AS STRING) AS forecast_holdout_gaps
FROM expected e
LEFT JOIN `fleetiq-analytics-2026.gold.forecast_daily` f
  ON f.model_version = 'eval' AND f.forecast_date = e.forecast_date
WHERE f.forecast_date IS NULL
   OR f.actual_trips IS NULL
   OR f.actual_trips <= 0
