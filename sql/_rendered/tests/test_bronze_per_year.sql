SELECT COUNT(*) AS offending_rows FROM (
-- test: each source year must equal its own shard, and no year may appear that is not expected.
-- Set equality both ways: the left join below could not see an extra source_year, because the
-- expected side never produced the row that would have joined it. An extra year is a defect, not
-- a surplus, so it must fail here.
WITH actual AS (
  SELECT source_year, COUNT(*) AS n
  FROM `fleetiq-analytics-2026.bronze.yellow_trips_all`
  GROUP BY source_year
), expected AS (
  SELECT 2018 AS source_year, 102871376 AS n UNION ALL
  SELECT 2019, 84598433 UNION ALL
  SELECT 2020, 24649081 UNION ALL
  SELECT 2021, 30904297 UNION ALL
  SELECT 2022, 36256539
), mismatched AS (
  SELECT e.source_year, a.n AS actual, e.n AS expected, 'row differs or is missing' AS why
  FROM expected AS e
  LEFT JOIN actual AS a USING (source_year)
  WHERE a.n IS NULL OR a.n != e.n
  UNION ALL
  SELECT a.source_year, a.n AS actual, NULL AS expected, 'unexpected source year' AS why
  FROM actual AS a
  LEFT JOIN expected AS e USING (source_year)
  WHERE e.source_year IS NULL
)
SELECT source_year, actual, expected, why FROM mismatched ORDER BY source_year
)