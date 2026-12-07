-- forecast holdout scores for the verified eval model only. One row, every metric a column.
-- f_t comes from ML.FORECAST on gold.m_demand_daily_eval (the model whose creation job id A2
-- recorded); the 84-day holdout is 2022-09-09..2022-12-01 and is never in that model's input.
-- D is the same in-sample 364-day seasonal difference over the 1,713 training dates, so
-- MASE_model and MASE_naive share one denominator. Zero divisors read 'n/a', never 0/infinity.
--
-- REFUSES TO SCORE A RECREATED MODEL. `gate` counts 1 only when the model's CURRENT CREATE_MODEL
-- job id, read at run time from region-US.INFORMATION_SCHEMA.JOBS, equals the approved id recorded
-- for A2. The final SELECT joins gate and emits rows only when it is 1; if the model was rebuilt
-- (a different creation job id), this query returns no score at all. Naming the model is not
-- proof it is the verified one, so the guard sits in the scoring SQL itself, not in prose.
WITH approved AS (
  SELECT 'fleetiq_20261206_105736_2cd3d4' AS approved_job_id
),
current_job AS (
  SELECT job_id
  FROM `fleetiq-analytics-2026.region-US.INFORMATION_SCHEMA.JOBS`
  WHERE statement_type = 'CREATE_MODEL'
    AND destination_table.dataset_id = 'gold'
    AND destination_table.table_id = 'm_demand_daily_eval'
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
    MODEL `fleetiq-analytics-2026.gold.m_demand_daily_eval`,
    STRUCT(84 AS horizon, 0.9 AS confidence_level)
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
  WHERE fc.forecast_date BETWEEN DATE '2022-09-09' AND DATE '2022-12-01'
),
training AS (
  SELECT service_date, CAST(trips AS FLOAT64) AS trips
  FROM `fleetiq-analytics-2026.gold.exec_daily`
  WHERE service_date BETWEEN DATE '2017-12-31' AND DATE '2022-09-08'
),
denominator AS (
  SELECT AVG(ABS(t.trips - l.trips)) AS d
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
  CAST(ROUND(d.d, 6) AS STRING) AS d_value
FROM metrics m
CROSS JOIN denominator d
CROSS JOIN gate g
WHERE g.ok = 1
