-- Experiment 2 holdout scores for gold.m_demand_daily_exp2. One row, every metric a column.
-- f_t comes from ML.FORECAST on the experiment-2 model (horizon 28); the holdout is
-- 2022-11-04..2022-12-01 and is never in that model's input. D is the production in-sample
-- 364-day seasonal difference, applied to experiment 2's own training window 2021-01-01..2022-11-03,
-- so both MASE values divide by that one number. Zero divisors read 'n/a', never 0/infinity.
--
-- REFUSES TO SCORE A RECREATED MODEL. `gate` counts 1 only when experiment 2's CURRENT CREATE_MODEL
-- job id equals the approved id recorded when it was pre-registered and run. If the model was
-- rebuilt, the final SELECT emits no score. The guard is in the SQL, not in prose.
WITH approved AS (
  SELECT 'fleetiq_20261206_114153_2e1251' AS approved_job_id
),
current_job AS (
  SELECT job_id
  FROM `fleetiq-analytics-2026.region-US.INFORMATION_SCHEMA.JOBS`
  WHERE statement_type = 'CREATE_MODEL'
    AND destination_table.dataset_id = 'gold'
    AND destination_table.table_id = 'm_demand_daily_exp2'
  QUALIFY ROW_NUMBER() OVER (ORDER BY creation_time DESC, job_id DESC) = 1
),
gate AS (
  SELECT COUNT(*) AS ok
  FROM approved a
  JOIN current_job c ON c.job_id = a.approved_job_id
),
forecast AS (
  SELECT
    DATE(forecast_timestamp) AS forecast_date,
    forecast_value AS f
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
training AS (
  SELECT service_date, CAST(trips AS FLOAT64) AS trips
  FROM `fleetiq-analytics-2026.gold.exec_daily`
  WHERE service_date BETWEEN DATE '2021-01-01' AND DATE '2022-11-03'
),
denominator AS (
  SELECT
    AVG(ABS(t.trips - l.trips)) AS d,
    COUNT(*) AS pair_count
  FROM training t
  JOIN training l
    ON l.service_date = DATE_SUB(t.service_date, INTERVAL 364 DAY)
),
metrics AS (
  SELECT
    COUNT(*) AS n,
    AVG(ABS(y - f)) AS mae_model,
    (100.0 / COUNT(*)) * SUM(ABS(y - f) / y) AS mape_model,
    AVG(ABS(y - b)) AS mae_naive
  FROM scored
)
SELECT
  CAST(m.n AS STRING) AS n_days,
  CAST(ROUND(m.mae_model, 6) AS STRING) AS mae_model,
  CAST(ROUND(m.mape_model, 6) AS STRING) AS mape_model,
  CASE WHEN d.d = 0 THEN 'n/a' ELSE CAST(ROUND(m.mae_model / d.d, 6) AS STRING) END AS mase_model,
  CAST(ROUND(m.mae_naive, 6) AS STRING) AS mae_naive,
  CASE WHEN d.d = 0 THEN 'n/a' ELSE CAST(ROUND(m.mae_naive / d.d, 6) AS STRING) END AS mase_naive,
  CASE WHEN m.mae_naive = 0 THEN 'n/a' ELSE CAST(ROUND(m.mae_model / m.mae_naive, 6) AS STRING) END AS relative_mae,
  CAST(ROUND(d.d, 6) AS STRING) AS d_value,
  CAST(d.pair_count AS STRING) AS d_pairs
FROM metrics m
CROSS JOIN denominator d
CROSS JOIN gate g
WHERE g.ok = 1
