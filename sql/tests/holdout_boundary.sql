-- Holdout, run through scripts/bq.ps1 against the production classifier, not a re-implementation.
-- Three boundary rows from the fixture, classified by bench.fixture_classified, which is
-- sql/silver/silver_classify_body.sql rendered over the fixture rows.
-- Expected: 12:00:00 accepted; 12:00:00.000001 and 12:00:01 rejected as reject_out_of_range_timestamp.
SELECT
  dropoff_datetime,
  TIMESTAMP_DIFF(dropoff_datetime, pickup_datetime, MICROSECOND) AS duration_us,
  IFNULL(reject_rule, 'accepted') AS verdict
FROM `fleetiq-analytics-2026.bench.fixture_classified`
WHERE pickup_datetime = TIMESTAMP '2021-06-01 06:00:00+00'
ORDER BY dropoff_datetime;
