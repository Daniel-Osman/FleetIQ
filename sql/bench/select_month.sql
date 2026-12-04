-- sql/bench/select_month.sql — M-02b selection: the month with the most rows in gold.zone_daily.
-- Ties break on month ascending, so two runs cannot disagree. first_day and last_day come from
-- the data, never from a constructed month boundary; 2017-12-31 is a real service date.
-- COUNT(*) is aliased trip_rows because `rows` is a reserved keyword in BigQuery.
-- Cap: 32 MiB (tasks/plan-m02b.md, Population).
SELECT FORMAT_DATE('%Y-%m', service_date) AS month,
       CAST(MIN(service_date) AS STRING) AS first_day,
       CAST(MAX(service_date) AS STRING) AS last_day,
       COUNT(*) AS trip_rows
FROM `fleetiq-analytics-2026.gold.zone_daily`
GROUP BY month
ORDER BY trip_rows DESC, month
LIMIT 1
