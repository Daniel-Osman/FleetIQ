-- eval: rule 5 counter.
SELECT CAST(rows_rejected AS STRING) AS n
FROM `fleetiq-analytics-2026.gold.reject_summary`
WHERE reject_rule = 'reject_negative_fare';
