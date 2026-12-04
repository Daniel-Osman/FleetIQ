-- eval: bronze = silver + rejects. Must be exactly 0.
SELECT CAST(bronze_rows - silver_rows - IFNULL(reject_rows, 0) AS STRING) AS n
FROM `fleetiq-analytics-2026.gold.build_facts`;
