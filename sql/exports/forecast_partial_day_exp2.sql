-- Experiment 2 corrected metrics under the partial-day rule,
-- docs/specs/SPEC-demand-forecast.md, Partial-day rule (2026-12-06).
-- f_t is re-read from ML.FORECAST on the existing gold.m_demand_daily_exp2 at the same horizon (28),
-- which is deterministic for a trained model; no retraining and no horizon change. y_t and b_t are
-- gold.exec_daily at t and t-364. D is the production formula over the exp-2 training window, with
-- every flagged day removed from both sides of each 364-day pair.
-- The frozen 28-day columns are the reproduction check against the published table.
WITH base AS (
  SELECT service_date, CAST(trips AS FLOAT64) AS trips
  FROM `fleetiq-analytics-2026.gold.exec_daily`
),
rule_pairs AS (
  SELECT b.service_date, l.trips AS prior_trips
  FROM base b
  JOIN base l
    ON DATE_DIFF(b.service_date, l.service_date, DAY) BETWEEN 7 AND 56
   AND MOD(DATE_DIFF(b.service_date, l.service_date, DAY), 7) = 0
),
rule_grouped AS (
  SELECT
    service_date,
    COUNT(*) AS prior_n,
    ARRAY_AGG(prior_trips ORDER BY prior_trips)[OFFSET(3)] AS lo,
    ARRAY_AGG(prior_trips ORDER BY prior_trips)[OFFSET(4)] AS hi
  FROM rule_pairs
  GROUP BY service_date
),
flagged AS (
  SELECT b.service_date
  FROM base b
  JOIN rule_grouped g USING (service_date)
  WHERE g.prior_n = 8
    AND b.trips < 0.10 * ((g.lo + g.hi) / 2.0)
),
forecast AS (
  SELECT DATE(forecast_timestamp) AS forecast_date, forecast_value AS f
  FROM ML.FORECAST(
    MODEL `fleetiq-analytics-2026.gold.m_demand_daily_exp2`,
    STRUCT(28 AS horizon, 0.9 AS confidence_level)
  )
),
scored AS (
  SELECT
    fc.forecast_date,
    CAST(a.trips AS FLOAT64) AS y,
    fc.f,
    CAST(b.trips AS FLOAT64) AS b
  FROM forecast fc
  JOIN `fleetiq-analytics-2026.gold.exec_daily` a
    ON a.service_date = fc.forecast_date
  JOIN `fleetiq-analytics-2026.gold.exec_daily` b
    ON b.service_date = DATE_SUB(fc.forecast_date, INTERVAL 364 DAY)
  WHERE fc.forecast_date BETWEEN DATE '2022-11-04' AND DATE '2022-12-01'
),
retained AS (
  SELECT * FROM scored
  WHERE forecast_date NOT IN (SELECT service_date FROM flagged)
),
training AS (
  SELECT service_date, CAST(trips AS FLOAT64) AS trips
  FROM `fleetiq-analytics-2026.gold.exec_daily`
  WHERE service_date BETWEEN DATE '2021-01-01' AND DATE '2022-11-03'
),
d_frozen AS (
  SELECT AVG(ABS(t.trips - l.trips)) AS d, COUNT(*) AS pairs
  FROM training t
  JOIN training l
    ON l.service_date = DATE_SUB(t.service_date, INTERVAL 364 DAY)
),
d_retained AS (
  SELECT AVG(ABS(t.trips - l.trips)) AS d, COUNT(*) AS pairs
  FROM training t
  JOIN training l
    ON l.service_date = DATE_SUB(t.service_date, INTERVAL 364 DAY)
  WHERE t.service_date NOT IN (SELECT service_date FROM flagged)
    AND l.service_date NOT IN (SELECT service_date FROM flagged)
),
m_frozen AS (
  SELECT
    COUNT(*) AS n,
    AVG(ABS(y - f)) AS mae_model,
    (100.0 / COUNT(*)) * SUM(ABS(y - f) / y) AS mape_model,
    AVG(ABS(y - b)) AS mae_naive
  FROM scored
),
m_retained AS (
  SELECT
    COUNT(*) AS n,
    AVG(ABS(y - f)) AS mae_model,
    (100.0 / COUNT(*)) * SUM(ABS(y - f) / y) AS mape_model,
    AVG(ABS(y - b)) AS mae_naive
  FROM retained
)
SELECT
  CAST(f.n AS STRING) AS n_frozen,
  CAST(ROUND(f.mae_model, 6) AS STRING) AS mae_model_frozen,
  CAST(ROUND(f.mape_model, 6) AS STRING) AS mape_model_frozen,
  CAST(ROUND(f.mae_naive, 6) AS STRING) AS mae_naive_frozen,
  CAST(ROUND(df.d, 6) AS STRING) AS d_frozen,
  CAST(df.pairs AS STRING) AS pairs_frozen,
  CAST(r.n AS STRING) AS n_retained,
  CAST(ROUND(r.mae_model, 6) AS STRING) AS mae_model_retained,
  CAST(ROUND(r.mape_model, 6) AS STRING) AS mape_model_retained,
  CASE WHEN dr.d = 0 THEN 'n/a' ELSE CAST(ROUND(r.mae_model / dr.d, 6) AS STRING) END AS mase_model_retained,
  CAST(ROUND(r.mae_naive, 6) AS STRING) AS mae_naive_retained,
  CASE WHEN dr.d = 0 THEN 'n/a' ELSE CAST(ROUND(r.mae_naive / dr.d, 6) AS STRING) END AS mase_naive_retained,
  CASE WHEN r.mae_naive = 0 THEN 'n/a' ELSE CAST(ROUND(r.mae_model / r.mae_naive, 6) AS STRING) END AS relative_mae_retained,
  CAST(ROUND(dr.d, 6) AS STRING) AS d_retained,
  CAST(dr.pairs AS STRING) AS pairs_retained,
  (SELECT STRING_AGG(FORMAT_DATE('%F', s.forecast_date), ', ' ORDER BY s.forecast_date)
   FROM scored s WHERE s.forecast_date IN (SELECT service_date FROM flagged)) AS excluded_holdout_dates,
  (SELECT STRING_AGG(FORMAT_DATE('%F', t.service_date), ', ' ORDER BY t.service_date)
   FROM training t WHERE t.service_date IN (SELECT service_date FROM flagged)) AS excluded_training_dates,
  CAST((SELECT COUNT(*) FROM flagged) AS STRING) AS flagged_days_series
FROM m_frozen f
CROSS JOIN m_retained r
CROSS JOIN d_frozen df
CROSS JOIN d_retained dr
