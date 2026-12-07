-- test: the frozen baseline is exactly gold.exec_daily.trips at forecast_date - 364 days.
-- Returns offending rows only; empty result = pass. It catches a stored baseline that differs
-- from the t-364 observation (an off-by-one lag lands here), a holdout date with no eval row,
-- and a duplicate (model_version, forecast_date) key among the eval rows.
WITH holdout AS (
  SELECT d AS forecast_date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-09-09', DATE '2022-12-01')) AS d
),
source AS (
  SELECT
    h.forecast_date,
    CAST(e.trips AS INT64) AS lag_trips
  FROM holdout h
  LEFT JOIN `fleetiq-analytics-2026.gold.exec_daily` e
    ON e.service_date = DATE_SUB(h.forecast_date, INTERVAL 364 DAY)
),
forecast AS (
  SELECT model_version, forecast_date, baseline_trips
  FROM `fleetiq-analytics-2026.gold.forecast_daily`
  WHERE model_version = 'eval'
),
duplicates AS (
  SELECT forecast_date, COUNT(*) AS n
  FROM forecast
  GROUP BY forecast_date
  HAVING COUNT(*) > 1
)
SELECT
  'baseline_value_differs' AS problem,
  CAST(s.forecast_date AS STRING) AS forecast_date,
  CONCAT('stored=', IFNULL(CAST(f.baseline_trips AS STRING), 'NULL'),
         ' t-364=', IFNULL(CAST(s.lag_trips AS STRING), 'NULL')) AS detail
FROM source s
JOIN forecast f USING (forecast_date)
WHERE f.baseline_trips IS DISTINCT FROM s.lag_trips
UNION ALL
SELECT 'holdout_date_without_eval_row', CAST(h.forecast_date AS STRING), 'no gold.forecast_daily eval row'
FROM holdout h
LEFT JOIN forecast f USING (forecast_date)
WHERE f.forecast_date IS NULL
UNION ALL
SELECT 'duplicate_eval_date', CAST(d.forecast_date AS STRING), CONCAT('rows=', CAST(d.n AS STRING))
FROM duplicates d
UNION ALL
-- A stored baseline that equals a neighbouring lag (t-365 or t-363) while differing from t-364
-- is named as an off-by-one here as well as by the value comparison above.
SELECT 'baseline_off_by_one_day', CAST(f.forecast_date AS STRING),
       CONCAT('stored=', CAST(f.baseline_trips AS STRING), ' matches a neighbouring lag, not t-364')
FROM forecast f
JOIN source s USING (forecast_date)
JOIN `fleetiq-analytics-2026.gold.exec_daily` e365
  ON e365.service_date = DATE_SUB(f.forecast_date, INTERVAL 365 DAY)
JOIN `fleetiq-analytics-2026.gold.exec_daily` e363
  ON e363.service_date = DATE_SUB(f.forecast_date, INTERVAL 363 DAY)
WHERE f.baseline_trips IS DISTINCT FROM s.lag_trips
  AND f.baseline_trips IN (e365.trips, e363.trips)
