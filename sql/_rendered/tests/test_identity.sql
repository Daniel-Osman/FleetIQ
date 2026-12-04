SELECT COUNT(*) AS offending_rows FROM (
-- test: bronze = silver + rejects, on the facts frozen at build time.
SELECT bronze_rows, silver_rows, reject_rows
FROM `fleetiq-analytics-2026.gold.build_facts`
WHERE bronze_rows != silver_rows + IFNULL(reject_rows, 0)
)