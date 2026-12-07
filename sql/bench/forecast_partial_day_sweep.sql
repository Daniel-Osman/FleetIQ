-- Partial-day sweep over the whole series, under the rule written in
-- docs/specs/SPEC-demand-forecast.md, Partial-day rule (2026-12-06):
--   a day is partial when trips(d) < 0.10 * median(trips(d-7k), k=1..8)
-- with the median over eight values taken as the mean of the 4th and 5th ordered values,
-- and a day judged only when all eight preceding same-weekday observations exist
-- (the first 56 days of the series are outside the rule and never flagged).
-- Benchmark/diagnostic file: sql/bench is not discovery-scanned. Returns one row per flagged
-- day, with the window membership flags the record needs.
WITH base AS (
  SELECT
    service_date,
    CAST(trips AS FLOAT64) AS trips
  FROM `fleetiq-analytics-2026.gold.exec_daily`
),
pairs AS (
  SELECT
    b.service_date,
    b.trips,
    l.trips AS prior_trips,
    DATE_DIFF(b.service_date, l.service_date, DAY) AS lag_days
  FROM base b
  JOIN base l
    ON DATE_DIFF(b.service_date, l.service_date, DAY) BETWEEN 7 AND 56
   AND MOD(DATE_DIFF(b.service_date, l.service_date, DAY), 7) = 0
),
grouped AS (
  SELECT
    service_date,
    ANY_VALUE(trips) AS trips,
    COUNT(*) AS prior_n,
    ARRAY_AGG(prior_trips ORDER BY prior_trips)[OFFSET(3)] AS lower_mid,
    ARRAY_AGG(prior_trips ORDER BY prior_trips)[OFFSET(4)] AS upper_mid
  FROM pairs
  GROUP BY service_date
),
judged AS (
  SELECT
    service_date,
    trips,
    (lower_mid + upper_mid) / 2.0 AS weekday_median
  FROM grouped
  WHERE prior_n = 8
),
flagged AS (
  SELECT
    service_date,
    trips,
    weekday_median,
    ROUND(trips / weekday_median, 6) AS ratio
  FROM judged
  WHERE trips < 0.10 * weekday_median
)
SELECT
  f.service_date,
  CAST(f.trips AS INT64) AS trips,
  ROUND(f.weekday_median, 3) AS weekday_median,
  f.ratio,
  f.service_date BETWEEN DATE '2017-12-31' AND DATE '2022-09-08' AS in_eval_train,
  f.service_date BETWEEN DATE '2021-01-01' AND DATE '2022-11-03' AS in_exp2_train,
  f.service_date BETWEEN DATE '2017-12-31' AND DATE '2022-12-01' AS in_live_train,
  f.service_date BETWEEN DATE '2022-09-09' AND DATE '2022-12-01' AS in_exp1_holdout,
  f.service_date BETWEEN DATE '2022-11-04' AND DATE '2022-12-01' AS in_exp2_holdout,
  (SELECT COUNT(*) FROM judged) AS judged_days,
  COUNT(*) OVER () AS flagged_days
FROM flagged f
ORDER BY f.service_date;
