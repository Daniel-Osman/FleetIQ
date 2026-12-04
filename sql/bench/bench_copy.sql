CREATE TABLE `fleetiq-analytics-2026.bench.zone_daily_unpartitioned`
OPTIONS(expiration_timestamp = TIMESTAMP_ADD(CURRENT_TIMESTAMP(), INTERVAL 3 HOUR))
AS SELECT * FROM `fleetiq-analytics-2026.gold.zone_daily`
