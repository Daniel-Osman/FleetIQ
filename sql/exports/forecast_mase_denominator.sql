-- forecast D: in-sample mean absolute 364-day seasonal difference over the training window.
-- 1,713 dates 2017-12-31..2022-09-08; 1,349 have a t-364 pair, the first 364 are excluded.
-- This is the one denominator both MASE values divide by; it is not recomputed per model.
WITH training AS (
  SELECT service_date, CAST(trips AS FLOAT64) AS trips
  FROM `fleetiq-analytics-2026.gold.exec_daily`
  WHERE service_date BETWEEN DATE '2017-12-31' AND DATE '2022-09-08'
)
SELECT CAST(ROUND(AVG(ABS(t.trips - l.trips)), 6) AS STRING) AS d_value
FROM training t
JOIN training l
  ON l.service_date = DATE_SUB(t.service_date, INTERVAL 364 DAY)
