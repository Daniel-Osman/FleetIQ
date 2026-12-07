-- test: shape and value contract of gold.forecast_daily. Returns offending rows only.
-- NULL is tested explicitly: a three-valued comparison such as lower > forecast would silently
-- pass a NULL endpoint, so every endpoint is checked with IS NULL first.
SELECT 'forecast_trips_null' AS problem,
       CAST(forecast_date AS STRING) AS forecast_date,
       model_version AS detail
FROM `fleetiq-analytics-2026.gold.forecast_daily`
WHERE forecast_trips IS NULL
UNION ALL
SELECT 'band_endpoint_null',
       CAST(forecast_date AS STRING),
       CONCAT(model_version,
              ' lower=', IFNULL(CAST(interval_lower AS STRING), 'NULL'),
              ' upper=', IFNULL(CAST(interval_upper AS STRING), 'NULL'))
FROM `fleetiq-analytics-2026.gold.forecast_daily`
WHERE interval_lower IS NULL OR interval_upper IS NULL
UNION ALL
SELECT 'band_out_of_order',
       CAST(forecast_date AS STRING),
       CONCAT(model_version,
              ' lower=', CAST(interval_lower AS STRING),
              ' forecast=', CAST(forecast_trips AS STRING),
              ' upper=', CAST(interval_upper AS STRING))
FROM `fleetiq-analytics-2026.gold.forecast_daily`
WHERE interval_lower > forecast_trips OR forecast_trips > interval_upper
UNION ALL
SELECT 'not_labelled_modelled',
       CAST(forecast_date AS STRING),
       CONCAT(model_version, ' is_modelled=', IFNULL(CAST(is_modelled AS STRING), 'NULL'))
FROM `fleetiq-analytics-2026.gold.forecast_daily`
WHERE is_modelled IS NOT TRUE
UNION ALL
SELECT 'eval_actual_missing_or_nonpositive',
       CAST(forecast_date AS STRING),
       CONCAT('actual=', IFNULL(CAST(actual_trips AS STRING), 'NULL'),
              ' baseline=', IFNULL(CAST(baseline_trips AS STRING), 'NULL'))
FROM `fleetiq-analytics-2026.gold.forecast_daily`
WHERE model_version = 'eval'
  AND (actual_trips IS NULL OR baseline_trips IS NULL OR actual_trips <= 0)
UNION ALL
SELECT 'live_actual_present',
       CAST(forecast_date AS STRING),
       CONCAT('actual=', IFNULL(CAST(actual_trips AS STRING), 'NULL'),
              ' baseline=', IFNULL(CAST(baseline_trips AS STRING), 'NULL'))
FROM `fleetiq-analytics-2026.gold.forecast_daily`
WHERE model_version = 'live'
  AND (actual_trips IS NOT NULL OR baseline_trips IS NOT NULL)
