-- Experiment 2 (amended pre-registration 2026-12-06): ARIMA_PLUS on training 2021-01-01..2022-11-03.
-- The 28-day holdout 2022-11-04..2022-12-01 is the last 28 days of the series and is never in this
-- model's input. horizon = 28 so ML.FORECAST starts 2022-11-04 and exactly spans that holdout.
-- One series, so no time_series_id. holiday_region is the spec's open question; the job answers it.
CREATE OR REPLACE MODEL `fleetiq-analytics-2026.gold.m_demand_daily_exp2`
OPTIONS (
  model_type = 'ARIMA_PLUS',
  time_series_timestamp_col = 'service_date',
  time_series_data_col = 'trips',
  horizon = 28,
  holiday_region = 'US'
) AS
SELECT service_date, trips
FROM `fleetiq-analytics-2026.gold.exec_daily`
WHERE service_date BETWEEN DATE '2021-01-01' AND DATE '2022-11-03'
