SELECT COUNT(*) AS offending_rows FROM (
-- test: the fixture really has 15 rows, so a lost INSERT cannot shrink the proof.
SELECT COUNT(*) AS fixture_rows
FROM `fleetiq-analytics-2026.bench.rule_fixture`
HAVING COUNT(*) != 15
)