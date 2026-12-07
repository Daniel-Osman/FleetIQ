-- forecast baseline holdout payload - data, not an eval. It returns 84 expected rows, which is
-- why it lives in exports/ and not tests/ (a test returns offending rows; 84 expected rows is not
-- a pass/fail shape). For each frozen holdout date t in 2022-09-09..2022-12-01, b_t = y_{t-364}:
-- the same weekday 52 weeks back, a real observation from gold.exec_daily, never a prediction.
SELECT
  holdout_date,
  CAST(lag.trips AS INT64) AS baseline_trips
FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-09-09', DATE '2022-12-01')) AS holdout_date
JOIN `fleetiq-analytics-2026.gold.exec_daily` lag
  ON lag.service_date = DATE_SUB(holdout_date, INTERVAL 364 DAY)
ORDER BY holdout_date;
