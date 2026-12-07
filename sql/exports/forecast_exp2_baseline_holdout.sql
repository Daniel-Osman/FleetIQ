-- Experiment 2 seasonal-naive baseline payload: 28 expected rows, holdout 2022-11-04..2022-12-01.
-- For each holdout date t, b_t = y_{t-364}: the same weekday 52 weeks back, a real observation from
-- gold.exec_daily, never a prediction. Same definition as experiment 1, on experiment 2's 28 days.
SELECT
  holdout_date,
  CAST(lag.trips AS INT64) AS baseline_trips
FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-11-04', DATE '2022-12-01')) AS holdout_date
JOIN `fleetiq-analytics-2026.gold.exec_daily` lag
  ON lag.service_date = DATE_SUB(holdout_date, INTERVAL 364 DAY)
ORDER BY holdout_date;
