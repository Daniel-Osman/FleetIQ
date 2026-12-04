SELECT COUNT(*) AS offending_rows FROM (
-- test: the fixture must conserve rows, not merely classify the ones that survive.
-- It runs against bench.fixture_classified — the production definition rendered over the fixture
-- by build.ps1 — so deleting a rule from production fails here too. The rule list is never
-- re-implemented in a test.
--
-- Four problems, unioned; zero rows = pass:
--   1 fixture row with no matching classifier row      (a dropped accepted row is caught)
--   2 classifier row with no matching fixture row      (an invented row is caught)
--   3 a classifier key appearing more than once        (a fan-out or a repeated row is caught)
--   4 a fixture key appearing more than once           (a broken fixture is caught)
-- The compared tuple carries the label (expected_rule vs reject_rule), so a row caught by the
-- wrong rule fails as well. A left join could not do this: a missing match looked like "accepted".
-- Each set difference is its own subquery: BigQuery refuses to mix EXCEPT and UNION ALL ungrouped.
WITH fx AS (
  SELECT TO_JSON_STRING(STRUCT(
    pickup_datetime, dropoff_datetime, trip_distance, fare_amount, total_amount,
    pickup_location_id, expected_rule AS label)) AS k
  FROM `fleetiq-analytics-2026.bench.rule_fixture`
),
cl AS (
  SELECT TO_JSON_STRING(STRUCT(
    pickup_datetime, dropoff_datetime, trip_distance, fare_amount, total_amount,
    pickup_location_id, reject_rule AS label)) AS k
  FROM (SELECT * FROM `fleetiq-analytics-2026.bench.fixture_classified` UNION ALL SELECT * FROM `fleetiq-analytics-2026.bench.fixture_classified` WHERE pickup_location_id = '264')
)
SELECT problem, k FROM (
  SELECT '1 fixture row missing from classifier output' AS problem, k FROM fx
  EXCEPT DISTINCT
  SELECT '1 fixture row missing from classifier output', k FROM cl
)
UNION ALL
SELECT problem, k FROM (
  SELECT '2 classifier row with no fixture row' AS problem, k FROM cl
  EXCEPT DISTINCT
  SELECT '2 classifier row with no fixture row', k FROM fx
)
UNION ALL
SELECT '3 duplicate classifier row' AS problem, k FROM (
  SELECT k FROM cl GROUP BY k HAVING COUNT(*) > 1
)
UNION ALL
SELECT '4 duplicate fixture row' AS problem, k FROM (
  SELECT k FROM fx GROUP BY k HAVING COUNT(*) > 1
)
)