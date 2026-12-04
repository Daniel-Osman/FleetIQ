SELECT COUNT(*) AS offending_rows FROM (
-- test: no counter may be missing, negative, or silently dead.
-- Changed 2026-11-24 (docs/decisions.md D15): reject_missing_dropoff and reject_null_fare are
-- genuinely 0 across all 279,279,726 rows, so a blanket "any zero fails" would be wrong. The
-- question that still has an answer: does the classifier still apply that rule at all?
-- Proof comes from classifier OUTPUT — bench.fixture_classified, which is the production view
-- definition rendered over the 12 fixture rows. It does not read the fixture's expected_rule list,
-- so deleting a CASE arm from production turns this red.
WITH fired AS (
  SELECT DISTINCT reject_rule
  FROM `fleetiq-analytics-2026.bench.fixture_classified`
  WHERE reject_rule IS NOT NULL
)
SELECT s.reject_rule, s.rows_rejected
FROM `fleetiq-analytics-2026.gold.reject_summary` AS s
LEFT JOIN fired AS f USING (reject_rule)
WHERE s.rows_rejected IS NULL
   OR s.rows_rejected < 0
   OR (s.rows_rejected = 0 AND f.reject_rule IS NULL)
)