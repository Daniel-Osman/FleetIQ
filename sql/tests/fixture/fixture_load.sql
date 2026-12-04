-- bench.rule_fixture - 15 synthetic rows with the rule each one must be caught by.
-- 7 single-rule rows, 2 valid rows, 3 boundary rows (exactly 6 h accepted; 6 h + 1 us and 6 h +
-- 1 s rejected), 3 precedence pairs: 1>2, 3>4, 5>6.
-- Carries the same column names as bronze.yellow_trips_all, so bench.fixture_classified is the
-- production classification definition rendered over these rows — not a re-implementation of it.
-- CTAS, not INSERT: the free tier blocks DML on an unlinked project.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.bench.rule_fixture` AS
SELECT * FROM UNNEST([
  STRUCT('valid_1' AS case_id, CAST(NULL AS STRING) AS expected_rule, 2021 AS source_year,
    TIMESTAMP '2021-06-01 12:00:00+00' AS pickup_datetime, TIMESTAMP '2021-06-01 12:20:00+00' AS dropoff_datetime,
    CAST(NULL AS INT64) AS passenger_count, NUMERIC '2.5' AS trip_distance, NUMERIC '10' AS fare_amount,
    NUMERIC '12' AS total_amount, CAST(NULL AS NUMERIC) AS tip_amount, '132' AS pickup_location_id,
    CAST(NULL AS STRING) AS dropoff_location_id),
  ('valid_2', NULL, 2019, TIMESTAMP '2019-02-03 08:00:00+00', TIMESTAMP '2019-02-03 08:15:00+00', NULL, NUMERIC '1.1', NUMERIC '7', NUMERIC '8.5', NULL, '161', NULL),
  ('r1_out_of_range', 'reject_out_of_range_timestamp', 2017, TIMESTAMP '2017-12-31 23:00:00+00', TIMESTAMP '2017-12-31 23:10:00+00', NULL, NUMERIC '1', NUMERIC '5', NUMERIC '6', NULL, '132', NULL),
  ('r2_missing_dropoff', 'reject_missing_dropoff', 2021, TIMESTAMP '2021-06-01 12:00:00+00', CAST(NULL AS TIMESTAMP), NULL, NUMERIC '2', NUMERIC '9', NUMERIC '10', NULL, '132', NULL),
  ('r3_unknown_bucket', 'reject_unknown_zone_bucket', 2021, TIMESTAMP '2021-06-01 12:00:00+00', TIMESTAMP '2021-06-01 12:10:00+00', NULL, NUMERIC '2', NUMERIC '9', NUMERIC '10', NULL, '264', NULL),
  ('r4_null_zone', 'reject_null_zone', 2021, TIMESTAMP '2021-06-01 12:00:00+00', TIMESTAMP '2021-06-01 12:10:00+00', NULL, NUMERIC '2', NUMERIC '9', NUMERIC '10', NULL, CAST(NULL AS STRING), NULL),
  ('r5_negative_fare', 'reject_negative_fare', 2021, TIMESTAMP '2021-06-01 12:00:00+00', TIMESTAMP '2021-06-01 12:10:00+00', NULL, NUMERIC '2', NUMERIC '-5', NUMERIC '10', NULL, '132', NULL),
  ('r6_null_fare', 'reject_null_fare', 2021, TIMESTAMP '2021-06-01 12:00:00+00', TIMESTAMP '2021-06-01 12:10:00+00', NULL, NUMERIC '2', CAST(NULL AS NUMERIC), CAST(NULL AS NUMERIC), NULL, '132', NULL),
  ('r7_zero_distance', 'reject_zero_distance', 2021, TIMESTAMP '2021-06-01 12:00:00+00', TIMESTAMP '2021-06-01 12:10:00+00', NULL, NUMERIC '0', NUMERIC '9', NUMERIC '10', NULL, '132', NULL),
  ('b1_exactly_six_hours', NULL, 2021, TIMESTAMP '2021-06-01 06:00:00+00', TIMESTAMP '2021-06-01 12:00:00+00', NULL, NUMERIC '2', NUMERIC '9', NUMERIC '10', NULL, '132', NULL),
  ('b2_six_hours_plus_us', 'reject_out_of_range_timestamp', 2021, TIMESTAMP '2021-06-01 06:00:00+00', TIMESTAMP '2021-06-01 12:00:00.000001+00', NULL, NUMERIC '2', NUMERIC '9', NUMERIC '10', NULL, '132', NULL),
  ('b3_six_hours_plus_second', 'reject_out_of_range_timestamp', 2021, TIMESTAMP '2021-06-01 06:00:00+00', TIMESTAMP '2021-06-01 12:00:01+00', NULL, NUMERIC '2', NUMERIC '9', NUMERIC '10', NULL, '132', NULL),
  ('p1_timestamp_beats_dropoff', 'reject_out_of_range_timestamp', 2017, TIMESTAMP '2017-06-01 12:00:00+00', CAST(NULL AS TIMESTAMP), NULL, NUMERIC '2', NUMERIC '9', NUMERIC '10', NULL, '132', NULL),
  ('p3_bucket_beats_null_zone', 'reject_unknown_zone_bucket', 2021, TIMESTAMP '2021-06-01 12:00:00+00', TIMESTAMP '2021-06-01 12:10:00+00', NULL, NUMERIC '2', NUMERIC '9', NUMERIC '10', NULL, '265', NULL),
  ('p5_negative_beats_null_fare', 'reject_negative_fare', 2021, TIMESTAMP '2021-06-01 12:00:00+00', TIMESTAMP '2021-06-01 12:10:00+00', NULL, NUMERIC '2', NUMERIC '-5', CAST(NULL AS NUMERIC), NULL, '132', NULL)
]);
