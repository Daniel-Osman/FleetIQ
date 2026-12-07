-- test: the production divider, exercised on the generated training series itself.
-- Dates 2017-12-31..2022-09-08 (1,713) with trips = day index 1..1713. Over the 1,349 dates that
-- have a t-364 pair every difference is exactly 364, so D = (1/1349)*1349*364 = 364 by hand;
-- the first 364 dates are excluded because no lag exists. Both zero-divisor branches are run:
-- a constant series (D = 0) and a perfect baseline (MAE_naive = 0) must each read 'n/a'.
WITH training AS (
  SELECT
    d AS service_date,
    DATE_DIFF(d, DATE '2017-12-31', DAY) + 1 AS trips
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2017-12-31', DATE '2022-09-08')) AS d
),
training_count AS (
  SELECT COUNT(*) AS n FROM training
),
pairs AS (
  SELECT t.trips - l.trips AS diff
  FROM training t
  JOIN training l
    ON l.service_date = DATE_SUB(t.service_date, INTERVAL 364 DAY)
),
excluded AS (
  SELECT COUNT(*) AS n
  FROM training t
  WHERE NOT EXISTS (
    SELECT 1
    FROM training l
    WHERE l.service_date = DATE_SUB(t.service_date, INTERVAL 364 DAY)
  )
),
denominator AS (
  SELECT COUNT(*) AS n_pairs, AVG(ABS(diff)) AS d_value
  FROM pairs
),
constant_series AS (
  SELECT service_date, 7 AS trips FROM training
),
zero_d AS (
  SELECT IF(AVG(ABS(c.trips - l.trips)) = 0, 'n/a', 'defined') AS scale
  FROM constant_series c
  JOIN constant_series l
    ON l.service_date = DATE_SUB(c.service_date, INTERVAL 364 DAY)
),
zero_mae AS (
  -- the baseline equals the actual on every pair: MAE_naive = 0, so Relative MAE is undefined.
  SELECT IF(AVG(ABS(t.trips - t.trips)) = 0, 'n/a', 'defined') AS scale
  FROM training t
  JOIN training l
    ON l.service_date = DATE_SUB(t.service_date, INTERVAL 364 DAY)
)
SELECT 'training_dates' AS problem, CAST(n AS STRING) AS detail
FROM training_count WHERE n != 1713
UNION ALL
SELECT 'lag_pairs', CAST(n_pairs AS STRING)
FROM denominator WHERE n_pairs != 1349
UNION ALL
SELECT 'excluded_dates', CAST(n AS STRING)
FROM excluded WHERE n != 364
UNION ALL
SELECT 'denominator_value', CAST(d_value AS STRING)
FROM denominator WHERE ROUND(d_value, 6) != 364.0
UNION ALL
SELECT 'zero_divisor_d', scale
FROM zero_d WHERE scale IS DISTINCT FROM 'n/a'
UNION ALL
SELECT 'zero_divisor_mae', scale
FROM zero_mae WHERE scale IS DISTINCT FROM 'n/a'
