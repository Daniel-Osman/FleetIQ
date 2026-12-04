-- eval: gold.exec_daily holds one row per service date, 1797 days.
SELECT COUNT(*) AS n
FROM `fleetiq-analytics-2026.gold.exec_daily`;
