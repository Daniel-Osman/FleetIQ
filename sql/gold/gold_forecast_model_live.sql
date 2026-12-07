-- sql/gold/gold_forecast_model_live.sql - ARIMA_PLUS delivery model on the full series.
-- Input is gold.exec_daily through 2022-12-01; the 14-day forward horizon has no observation.
-- Same options as the eval model except the window and the 14-day horizon.
CREATE OR REPLACE MODEL `fleetiq-analytics-2026.gold.m_demand_daily_live`
OPTIONS (
  model_type = 'ARIMA_PLUS',
  time_series_timestamp_col = 'service_date',
  time_series_data_col = 'trips',
  horizon = 14,
  holiday_region = 'US'
) AS
SELECT service_date, trips
FROM `fleetiq-analytics-2026.gold.exec_daily`
WHERE service_date <= '2022-12-01'
