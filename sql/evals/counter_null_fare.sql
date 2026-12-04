-- eval: rule 6 counter. Zero over the full population; the fixture proves the rule fires.
SELECT CAST(rows_rejected AS STRING) AS n
FROM `fleetiq-analytics-2026.gold.reject_summary`
WHERE reject_rule = 'reject_null_fare';
