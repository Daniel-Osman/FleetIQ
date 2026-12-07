-- eval: seasonal-naive baseline MAE over the 84 frozen holdout days, one scalar.
-- MAE_naive = (1/84) * SUM(ABS(y_t - b_t)), with y_t = gold.exec_daily.trips on the holdout date
-- and b_t = the same table's trips at t-364 (same weekday, 52 weeks back). No model in the path.
-- Rounded to 6 dp and returned as a string so the gate's one-scalar contract compares one stable
-- value; the value is frozen in evals/cases.psd1 from this file's own printed run.
SELECT CAST(ROUND(AVG(ABS(actual.trips - lag.trips)), 6) AS STRING) AS mae_naive
FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-09-09', DATE '2022-12-01')) AS holdout_date
JOIN `fleetiq-analytics-2026.gold.exec_daily` actual
  ON actual.service_date = holdout_date
JOIN `fleetiq-analytics-2026.gold.exec_daily` lag
  ON lag.service_date = DATE_SUB(holdout_date, INTERVAL 364 DAY);
