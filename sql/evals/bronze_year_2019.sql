-- eval: 2019 rows equal that shard's metadata count.
SELECT COUNT(*) AS n
FROM `fleetiq-analytics-2026.bronze.yellow_trips_all`
WHERE source_year = 2019;
