-- eval: any row whose interval_lower or interval_upper is NULL. An explicit count, because a
-- NULL comparison passes silently. Expected 0.
SELECT CAST(COUNT(*) AS STRING) AS forecast_band_nulls
FROM `fleetiq-analytics-2026.gold.forecast_daily`
WHERE interval_lower IS NULL OR interval_upper IS NULL
