-- silver_build.sql — the whole silver build in ONE job and ONE bronze pass.
--
-- bench.classification holds one reject_rule verdict per silver row, read from the deployed view
-- that build.ps1 rendered from sql/silver/silver_classify_body.sql. No CASE is repeated here.
--
-- Why only the verdict column is stored: the full projection is 158.8 B/row = 41.3 GiB and the
-- free tier refused even a temporary copy (`Quota exceeded: Your project exceeded quota for free
-- storage for projects.`). The verdict column measures 0.782 B/row = 0.20 GiB (D10).
--
-- The seven counters are independent SUM(CASE WHEN ...) expressions over that one materialised
-- pass — not a second or third scan of bronze. DDL and SELECT only: the free tier refuses DML.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.bench.classification` AS
SELECT reject_rule
FROM `fleetiq-analytics-2026.silver.yellow_trips_classified`;

-- gold.reject_summary — one row per rule, always seven rows, so a rule that counts zero shows.
-- Every counter is its own SUM(CASE WHEN ...) over the pass above; no rule is nested in another.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.gold.reject_summary` AS
WITH counted AS (
  SELECT
    FORMAT_TIMESTAMP('%Y%m%dT%H%M%SZ', CURRENT_TIMESTAMP()) AS build_id,
    CURRENT_TIMESTAMP() AS built_at,
    SUM(CASE WHEN reject_rule = 'reject_out_of_range_timestamp' THEN 1 ELSE 0 END) AS r1,
    SUM(CASE WHEN reject_rule = 'reject_missing_dropoff' THEN 1 ELSE 0 END) AS r2,
    SUM(CASE WHEN reject_rule = 'reject_unknown_zone_bucket' THEN 1 ELSE 0 END) AS r3,
    SUM(CASE WHEN reject_rule = 'reject_null_zone' THEN 1 ELSE 0 END) AS r4,
    SUM(CASE WHEN reject_rule = 'reject_negative_fare' THEN 1 ELSE 0 END) AS r5,
    SUM(CASE WHEN reject_rule = 'reject_null_fare' THEN 1 ELSE 0 END) AS r6,
    SUM(CASE WHEN reject_rule = 'reject_zero_distance' THEN 1 ELSE 0 END) AS r7
  FROM `fleetiq-analytics-2026.bench.classification`
)
SELECT build_id, built_at, 'reject_out_of_range_timestamp' AS reject_rule, r1 AS rows_rejected FROM counted
UNION ALL SELECT build_id, built_at, 'reject_missing_dropoff', r2 FROM counted
UNION ALL SELECT build_id, built_at, 'reject_unknown_zone_bucket', r3 FROM counted
UNION ALL SELECT build_id, built_at, 'reject_null_zone', r4 FROM counted
UNION ALL SELECT build_id, built_at, 'reject_negative_fare', r5 FROM counted
UNION ALL SELECT build_id, built_at, 'reject_null_fare', r6 FROM counted
UNION ALL SELECT build_id, built_at, 'reject_zero_distance', r7 FROM counted
ORDER BY reject_rule;

-- gold.build_facts — bronze from table metadata, silver and rejects from the same one pass.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.gold.build_facts` AS
SELECT
  (SELECT COUNT(*) FROM `fleetiq-analytics-2026.bronze.yellow_trips_all`) AS bronze_rows,
  (SELECT SUM(CASE WHEN reject_rule IS NULL THEN 1 ELSE 0 END)
     FROM `fleetiq-analytics-2026.bench.classification`) AS silver_rows,
  (SELECT SUM(rows_rejected) FROM `fleetiq-analytics-2026.gold.reject_summary`) AS reject_rows,
  (SELECT MAX(build_id) FROM `fleetiq-analytics-2026.gold.reject_summary`) AS build_id;

SELECT bronze_rows, silver_rows, IFNULL(reject_rows, 0) AS reject_rows,
       bronze_rows = silver_rows + IFNULL(reject_rows, 0) AS identity_holds
FROM `fleetiq-analytics-2026.gold.build_facts`;
