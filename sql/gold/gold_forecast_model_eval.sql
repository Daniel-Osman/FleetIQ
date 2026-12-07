-- sql/gold/gold_forecast_model_eval.sql - ARIMA_PLUS eval model on the frozen training window.
-- Input is exactly gold.exec_daily where service_date <= 2022-09-08. The 84-day holdout
-- (2022-09-09..2022-12-01) is never in this model's input. One series, so no time_series_id.
-- holiday_region is the spec's open question; this job's output answers whether it is accepted.
CREATE OR REPLACE MODEL `fleetiq-analytics-2026.gold.m_demand_daily_eval`
OPTIONS (
  model_type = 'ARIMA_PLUS',
  time_series_timestamp_col = 'service_date',
  time_series_data_col = 'trips',
  horizon = 84,
  holiday_region = 'US'
) AS
SELECT service_date, trips
FROM `fleetiq-analytics-2026.gold.exec_daily`
WHERE service_date <= '2022-09-08'
