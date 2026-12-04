-- recompute_foundation.sql — the gate's one live pass over the deployed view.
-- Returned row is compared, column by column, to the frozen facts and the summary table.
-- A different expression from bench.classification: this reads silver.yellow_trips_classified.
SELECT
  SUM(CASE WHEN reject_rule IS NULL THEN 1 ELSE 0 END) AS silver_rows,
  SUM(CASE WHEN reject_rule = 'reject_out_of_range_timestamp' THEN 1 ELSE 0 END) AS reject_out_of_range_timestamp,
  SUM(CASE WHEN reject_rule = 'reject_missing_dropoff' THEN 1 ELSE 0 END) AS reject_missing_dropoff,
  SUM(CASE WHEN reject_rule = 'reject_unknown_zone_bucket' THEN 1 ELSE 0 END) AS reject_unknown_zone_bucket,
  SUM(CASE WHEN reject_rule = 'reject_null_zone' THEN 1 ELSE 0 END) AS reject_null_zone,
  SUM(CASE WHEN reject_rule = 'reject_negative_fare' THEN 1 ELSE 0 END) AS reject_negative_fare,
  SUM(CASE WHEN reject_rule = 'reject_null_fare' THEN 1 ELSE 0 END) AS reject_null_fare,
  SUM(CASE WHEN reject_rule = 'reject_zero_distance' THEN 1 ELSE 0 END) AS reject_zero_distance
FROM `fleetiq-analytics-2026.silver.yellow_trips_classified`;
