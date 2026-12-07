-- sql/gold/gold_forecast_daily.sql - exactly 98 modelled rows: 84 eval holdout + 14 live forward.
-- The eval model forecasts the frozen holdout; the live model forecasts the 14 forward days.
-- actual_trips and baseline_trips are joined from gold.exec_daily; the baseline is the value at
-- forecast_date - 364 days (same weekday, 52 weeks back), an observation, not a prediction.
-- model_job_id is read from INFORMATION_SCHEMA.JOBS here, so it is never retyped or hand-set.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.gold.forecast_daily`
AS
WITH model_jobs AS (
  SELECT
    destination_table.table_id AS model_name,
    job_id
  FROM `fleetiq-analytics-2026.region-US.INFORMATION_SCHEMA.JOBS`
  WHERE statement_type = 'CREATE_MODEL'
    AND destination_table.dataset_id = 'gold'
    AND destination_table.table_id IN ('m_demand_daily_eval', 'm_demand_daily_live')
    AND creation_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 7 DAY)
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY destination_table.table_id
    ORDER BY creation_time DESC, job_id DESC
  ) = 1
),
eval_forecast AS (
  SELECT
    'eval' AS model_version,
    DATE(forecast_timestamp) AS forecast_date,
    forecast_value AS forecast_trips,
    prediction_interval_lower_bound AS interval_lower,
    prediction_interval_upper_bound AS interval_upper
  FROM ML.FORECAST(
    MODEL `fleetiq-analytics-2026.gold.m_demand_daily_eval`,
    STRUCT(84 AS horizon, 0.9 AS confidence_level)
  )
),
live_forecast AS (
  SELECT
    'live' AS model_version,
    DATE(forecast_timestamp) AS forecast_date,
    forecast_value AS forecast_trips,
    prediction_interval_lower_bound AS interval_lower,
    prediction_interval_upper_bound AS interval_upper
  FROM ML.FORECAST(
    MODEL `fleetiq-analytics-2026.gold.m_demand_daily_live`,
    STRUCT(14 AS horizon, 0.9 AS confidence_level)
  )
),
forecast AS (
  SELECT * FROM eval_forecast
  UNION ALL
  SELECT * FROM live_forecast
)
SELECT
  f.model_version,
  mj.job_id AS model_job_id,
  f.forecast_date,
  f.forecast_trips,
  f.interval_lower,
  f.interval_upper,
  IF(f.model_version = 'eval', CAST(actual.trips AS INT64), NULL) AS actual_trips,
  IF(f.model_version = 'eval', CAST(lag.trips AS INT64), NULL) AS baseline_trips,
  TRUE AS is_modelled
FROM forecast f
JOIN model_jobs mj
  ON mj.model_name = IF(f.model_version = 'eval', 'm_demand_daily_eval', 'm_demand_daily_live')
LEFT JOIN `fleetiq-analytics-2026.gold.exec_daily` actual
  ON f.model_version = 'eval' AND actual.service_date = f.forecast_date
LEFT JOIN `fleetiq-analytics-2026.gold.exec_daily` lag
  ON f.model_version = 'eval' AND lag.service_date = DATE_SUB(f.forecast_date, INTERVAL 364 DAY)
