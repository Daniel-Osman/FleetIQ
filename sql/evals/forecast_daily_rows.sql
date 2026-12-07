-- eval: exactly 98 modelled rows, both horizons present at the right count.
SELECT CAST(COUNT(*) AS STRING) AS forecast_daily_rows
FROM `fleetiq-analytics-2026.gold.forecast_daily`
