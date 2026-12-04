-- eval: rule 1 counter.
SELECT CAST(rows_rejected AS STRING) AS n
FROM `fleetiq-analytics-2026.gold.reject_summary`
WHERE reject_rule = 'reject_out_of_range_timestamp';
