SELECT COUNT(*) AS offending_rows FROM (
-- test: exactly the seven expected rules appear, no more, no fewer.
SELECT actual_rules, expected_rules
FROM (
  SELECT
    (SELECT STRING_AGG(rule, ',' ORDER BY rule) FROM (SELECT DISTINCT reject_rule AS rule FROM `fleetiq-analytics-2026.gold.reject_summary`)) AS actual_rules,
    'reject_missing_dropoff,reject_negative_fare,reject_null_fare,reject_null_zone,reject_out_of_range_timestamp,reject_unknown_zone_bucket,reject_zero_distance' AS expected_rules
)
WHERE actual_rules != expected_rules
)