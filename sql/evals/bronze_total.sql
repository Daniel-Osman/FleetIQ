-- eval: the bronze view returns every row of the five shards, once.
SELECT COUNT(*) AS n
FROM `fleetiq-analytics-2026.bronze.yellow_trips_all`;
