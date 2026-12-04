-- Injection: the identity inputs with the negative-fare rejects removed. One row, no copy.
-- Breaks bronze = silver + rejects on purpose, by exactly the counter it drops, so the gate's
-- identity check has something to catch. A real copy of clean would be ~35 GiB and does not fit
-- the free tier (measured, docs/decisions.md D10); this mutation tests the same arithmetic.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.bench.tmp_clean_dropneg` AS
SELECT
  bronze_rows,
  silver_rows,
  IFNULL(reject_rows, 0)
    - IFNULL((
        SELECT rows_rejected
        FROM `fleetiq-analytics-2026.gold.reject_summary`
        WHERE reject_rule = 'reject_negative_fare'
      ), 0) AS reject_rows
FROM `fleetiq-analytics-2026.gold.build_facts`;
