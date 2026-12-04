-- eval: gold.zone_daily holds one row per (service_date, zone_id), 402813 of them.
SELECT COUNT(*) AS n
FROM `fleetiq-analytics-2026.gold.zone_daily`;
