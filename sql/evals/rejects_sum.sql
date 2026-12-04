-- eval: the seven counters sum to the reject total.
SELECT CAST(SUM(rows_rejected) AS STRING) AS n
FROM `fleetiq-analytics-2026.gold.reject_summary`;
