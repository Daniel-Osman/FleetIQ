SELECT COUNT(*) AS offending_rows FROM (
-- test: the seven counters must account for every rejected row exactly once.
-- Each rejected row carries one rule, so SUM(rows_rejected) must equal the classified reject
-- count. A rule dropped from the summary, or counted twice, breaks this.
WITH s AS (
  SELECT SUM(rows_rejected) AS summary_rows
  FROM `fleetiq-analytics-2026.gold.reject_summary`
), c AS (
  SELECT COUNT(*) AS classified_rows
  FROM `fleetiq-analytics-2026.bench.classification`
  WHERE reject_rule IS NOT NULL
)
SELECT s.summary_rows, c.classified_rows
FROM s, c
WHERE IFNULL(s.summary_rows, -1) != c.classified_rows
)