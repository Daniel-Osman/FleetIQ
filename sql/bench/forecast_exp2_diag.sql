-- Experiment 2 diagnostic (not part of discovery): daily scored rows for the 28-day holdout.
-- Checks the MAPE scale against MAE and shows every ratio, so a surprising percentage is explained
-- by the data rather than accepted blindly. f_t from the experiment-2 model at horizon 28.
WITH forecast AS (
  SELECT DATE(forecast_timestamp) AS forecast_date, forecast_value AS f
  FROM ML.FORECAST(
    MODEL `fleetiq-analytics-2026.gold.m_demand_daily_exp2`,
    STRUCT(28 AS horizon, 0.9 AS confidence_level)
  )
)
SELECT
  fc.forecast_date,
  CAST(a.trips AS FLOAT64) AS y,
  ROUND(fc.f, 3) AS f,
  ROUND(ABS(a.trips - fc.f), 3) AS abs_err,
  ROUND(ABS(a.trips - fc.f) / a.trips, 6) AS ratio
FROM forecast fc
JOIN `fleetiq-analytics-2026.gold.exec_daily` a
  ON a.service_date = fc.forecast_date
WHERE fc.forecast_date BETWEEN DATE '2022-11-04' AND DATE '2022-12-01'
ORDER BY fc.forecast_date
