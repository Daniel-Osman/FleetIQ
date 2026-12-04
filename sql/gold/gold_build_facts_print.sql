SELECT bronze_rows, silver_rows, IFNULL(reject_rows, 0) AS reject_rows,
       bronze_rows = silver_rows + IFNULL(reject_rows, 0) AS identity_holds
FROM `fleetiq-analytics-2026.gold.build_facts`;
