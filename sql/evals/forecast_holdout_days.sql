-- eval: the frozen holdout, not a shorter one. 84 distinct eval dates.
SELECT CAST(COUNT(DISTINCT forecast_date) AS STRING) AS forecast_holdout_days
FROM `fleetiq-analytics-2026.gold.forecast_daily`
WHERE model_version = 'eval'
