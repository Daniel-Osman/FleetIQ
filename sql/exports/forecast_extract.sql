-- sql/exports/forecast_extract.sql - one capped query, ONE CELL, that supplies site/data/forecast.json.
-- The document is built in BigQuery with TO_JSON_STRING(STRUCT(...)) and written verbatim by the
-- caller: {source, is_modelled, fields, rows, metrics, model_job_ids, scoring_job_ids}. One row and
-- one column means the client's display limit cannot cut it; the client prints 100 rows unless
-- `--max_rows` is passed, and the earlier column-per-field version came back as 100 of 126 rows with
-- no error (docs/costs/forecast.md, D44).
--
-- Rows: 126 = 84 eval + 14 live from gold.forecast_daily (experiment 1) plus experiment 2's 28
-- holdout days re-read from its trained model at the same horizon (deterministic). Every row is a
-- model output, so is_modelled is TRUE on all of them; actual_trips and baseline_trips are
-- observations carried beside the forecast, never relabelled modelled.
--
-- RECORDED METRICS, NOT PRODUCED HERE. The published MAE, MAPE, MASE (with its D), Relative MAE and
-- D pair count are the figures the guarded score jobs emitted: experiment 1
-- fleetiq_20261206_132151_2ea011, experiment 2 fleetiq_20261206_132256_94c337. They are copied
-- unchanged into `frozen` and emitted with source "recorded" and the producing job id. This query
-- DOES recompute the same figures from the gated rows and each model's own training window, but
-- only as a check: if any recomputed value differs from its frozen constant, `verify` counts a
-- mismatch and the final SELECT emits no row at all. A number never leaves here computed by the
-- export and stamped with the score job's id - it either matches the recorded value or nothing is
-- emitted.
--
-- FAIL-CLOSED ON NULL AND ON ROW COUNTS. Every comparison in `verify` first rejects a NULL on
-- either side, because SQL evaluates `NULL >= x` and `NULL != x` as UNKNOWN and a bare comparison
-- would let a NULL metric pass unverified. The final gate also requires the gated rows to number
-- 84 exp1 eval + 14 exp1 live + 28 exp2, counted from `series`; a short, over or gated-away series
-- emits no payload row, so a dropped row cannot hide behind an unchanged eval metric.
--
-- FAIL-CLOSED ON DATES, PROVED IN BOTH DIRECTIONS. A row count cannot see a date that moved: one
-- eval day shifted onto 2022-09-08 (the last training date) keeps the count at 84 and, because the
-- metrics recompute from the same rows, leaves every recorded figure unchanged - the earlier gate
-- emitted a payload for exactly that shift. The export's own (experiment, model_version,
-- forecast_date) set is compared with the frozen calendar by EXCEPT in both directions, so a
-- shifted date (one missing AND one extra), a missing date and an extra date each count, and a
-- duplicate key counts too. An explicit training-window exclusion backs the calendar up: no exp1
-- row may fall on or before 2022-09-08, and no exp2 row on or before 2022-11-03. Any calendar
-- mismatch or exclusion hit emits no payload row.
--
-- D, the MASE denominator, is recomputed from the training observations in gold.exec_daily (the
-- table the baseline already reads), bounded to each model's own window: 1,349 lag pairs
-- (85,169.510007) for experiment 1, 308 pairs (28,408.694805) for experiment 2. It is checked
-- against the frozen value and emitted as recorded. No extra observation rows travel in the
-- payload, because the data needed to re-derive D is already read; carrying those rows would widen
-- the file for a check that already runs at no extra scan.
--
-- GATED ON THE APPROVED CREATE_MODEL JOB IDS - a row is emitted only for the model that was
-- approved, never relabelled with whatever job is newest. Experiment 1 reads each row's own
-- gold.forecast_daily.model_job_id and keeps it only when it equals the approved id for that
-- version (eval fleetiq_20261206_105736_2cd3d4, live fleetiq_20261206_105809_7c6ae0); a stored row
-- carrying any other id yields nothing. Experiment 2 reuses the scorer's approved/current_job/gate
-- shape: ML.FORECAST rows pass only when the model's CURRENT CREATE_MODEL job id
-- (fleetiq_20261206_114153_2e1251) equals the approved one, so a recreated model yields zero rows.
--
-- Job ids travel in the file and are the ids actually proved. model_job_id is the per-row job that
-- produced the forecast (exp 1: the row's own id; exp 2: the current job the gate proved equal to
-- the approved one). scoring_job_id is the guarded published scoring run each experiment's figures
-- reproduce - exp1 fleetiq_20261206_132151_2ea011, exp2 fleetiq_20261206_132256_94c337 - carried
-- only on rows that survived the gate, and repeated as the `job_id` of every recorded metric. The
-- export job is a separate execution: its id is the run-log row for this file, never written into
-- the payload, so it can never be mistaken for the score job.

WITH approved AS (
  SELECT
    'fleetiq_20261206_105736_2cd3d4' AS eval_job_id,
    'fleetiq_20261206_105809_7c6ae0' AS live_job_id,
    'fleetiq_20261206_114153_2e1251' AS exp2_job_id
),
current_job AS (
  SELECT job_id
  FROM `fleetiq-analytics-2026.region-US.INFORMATION_SCHEMA.JOBS`
  WHERE statement_type = 'CREATE_MODEL'
    AND destination_table.dataset_id = 'gold'
    AND destination_table.table_id = 'm_demand_daily_exp2'
  QUALIFY ROW_NUMBER() OVER (ORDER BY creation_time DESC, job_id DESC) = 1
),
exp2_gate AS (
  SELECT COUNT(*) AS ok
  FROM approved a
  JOIN current_job c ON c.job_id = a.exp2_job_id
),
exp1_rows AS (
  SELECT
    'exp1' AS experiment,
    f.model_version,
    f.model_job_id AS model_job_id,
    IF(f.model_version = 'eval', 'fleetiq_20261206_132151_2ea011', '') AS scoring_job_id,
    f.forecast_date,
    f.actual_trips,
    f.forecast_trips,
    f.interval_lower,
    f.interval_upper,
    f.baseline_trips,
    TRUE AS is_modelled
  FROM `fleetiq-analytics-2026.gold.forecast_daily` f
  CROSS JOIN approved a
  WHERE f.model_version IN ('eval', 'live')
    AND (
      (f.model_version = 'eval' AND f.model_job_id = a.eval_job_id)
      OR (f.model_version = 'live' AND f.model_job_id = a.live_job_id)
    )
),
exp2_forecast AS (
  SELECT
    DATE(forecast_timestamp) AS forecast_date,
    forecast_value AS forecast_trips,
    prediction_interval_lower_bound AS interval_lower,
    prediction_interval_upper_bound AS interval_upper
  FROM ML.FORECAST(
    MODEL `fleetiq-analytics-2026.gold.m_demand_daily_exp2`,
    STRUCT(28 AS horizon, 0.9 AS confidence_level)
  )
),
exp2_rows AS (
  SELECT
    'exp2' AS experiment,
    'exp2' AS model_version,
    c.job_id AS model_job_id,
    'fleetiq_20261206_132256_94c337' AS scoring_job_id,
    fc.forecast_date,
    CAST(a.trips AS INT64) AS actual_trips,
    fc.forecast_trips,
    fc.interval_lower,
    fc.interval_upper,
    CAST(b.trips AS INT64) AS baseline_trips,
    TRUE AS is_modelled
  FROM exp2_forecast fc
  JOIN `fleetiq-analytics-2026.gold.exec_daily` a
    ON a.service_date = fc.forecast_date
  JOIN `fleetiq-analytics-2026.gold.exec_daily` b
    ON b.service_date = DATE_SUB(fc.forecast_date, INTERVAL 364 DAY)
  CROSS JOIN current_job c
  CROSS JOIN exp2_gate g
  WHERE fc.forecast_date BETWEEN DATE '2022-11-04' AND DATE '2022-12-01'
    AND g.ok = 1
),
series AS (
  SELECT * FROM exp1_rows
  UNION ALL
  SELECT * FROM exp2_rows
),
-- The frozen calendar, keyed the same way as `series`. exp1 eval is the 84-day holdout
-- 2022-09-09..2022-12-01, exp1 live the 14 forward days after it, exp2 its 28-day holdout.
expected_dates AS (
  SELECT 'exp1' AS experiment, 'eval' AS model_version, d AS forecast_date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-09-09', DATE '2022-12-01')) AS d
  UNION ALL
  SELECT 'exp1', 'live', d
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-12-02', DATE '2022-12-15')) AS d
  UNION ALL
  SELECT 'exp2', 'exp2', d
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-11-04', DATE '2022-12-01')) AS d
),
-- EXCEPT both ways: a shifted date is one missing and one extra, so both counts move. Neither
-- direction alone catches a swap that keeps the total; both together do.
date_missing AS (
  SELECT experiment, model_version, forecast_date
  FROM expected_dates
  EXCEPT DISTINCT
  SELECT experiment, model_version, forecast_date
  FROM series
),
date_extra AS (
  SELECT experiment, model_version, forecast_date
  FROM series
  EXCEPT DISTINCT
  SELECT experiment, model_version, forecast_date
  FROM expected_dates
),
date_duplicate AS (
  SELECT experiment, model_version, forecast_date, COUNT(*) AS n
  FROM series
  GROUP BY experiment, model_version, forecast_date
  HAVING COUNT(*) > 1
),
-- The explicit training-window exclusion, independent of the calendar: even if the expected_dates
-- block is later edited, a row that lands inside a model's training input still stops the payload.
-- Counted as a UNION ALL rather than scalar subqueries: BigQuery refuses correlated subqueries over
-- CTE tables, so each count is its own row and the final gate sums them.
date_check AS (
  SELECT 'missing' AS kind, COUNT(*) AS n FROM date_missing
  UNION ALL
  SELECT 'extra', COUNT(*) FROM date_extra
  UNION ALL
  SELECT 'duplicate', COUNT(*) FROM date_duplicate
  UNION ALL
  SELECT 'training', COUNT(*) FROM series
    WHERE (experiment = 'exp1' AND forecast_date <= DATE '2022-09-08')
       OR (experiment = 'exp2' AND forecast_date <= DATE '2022-11-03')
),
-- Expected row counts, counted from the GATED rows (`series`), never from the frozen constants.
-- A series that is short, over, or gated away yields zero payload rows. Without this, dropping
-- experiment 1's live rows leaves the eval metrics unchanged, `verify` stays clean, and the live
-- series disappears silently.
series_counts AS (
  SELECT
    COUNTIF(experiment = 'exp1' AND model_version = 'eval') AS exp1_eval_n,
    COUNTIF(experiment = 'exp1' AND model_version = 'live') AS exp1_live_n,
    COUNTIF(experiment = 'exp2') AS exp2_n
  FROM series
),
base AS (
  SELECT service_date, CAST(trips AS FLOAT64) AS trips
  FROM `fleetiq-analytics-2026.gold.exec_daily`
),
train1 AS (
  SELECT service_date, trips FROM base
  WHERE service_date BETWEEN DATE '2017-12-31' AND DATE '2022-09-08'
),
train2 AS (
  SELECT service_date, trips FROM base
  WHERE service_date BETWEEN DATE '2021-01-01' AND DATE '2022-11-03'
),
d_exp1 AS (
  SELECT AVG(ABS(t.trips - l.trips)) AS d, COUNT(*) AS lag_pairs
  FROM train1 t
  JOIN train1 l ON l.service_date = DATE_SUB(t.service_date, INTERVAL 364 DAY)
),
d_exp2 AS (
  SELECT AVG(ABS(t.trips - l.trips)) AS d, COUNT(*) AS lag_pairs
  FROM train2 t
  JOIN train2 l ON l.service_date = DATE_SUB(t.service_date, INTERVAL 364 DAY)
),
m_exp1 AS (
  SELECT
    COUNT(*) AS n,
    AVG(ABS(CAST(actual_trips AS FLOAT64) - forecast_trips)) AS mae_model,
    AVG(ABS(CAST(actual_trips AS FLOAT64) - CAST(baseline_trips AS FLOAT64))) AS mae_naive,
    (100.0 / COUNT(*)) * SUM(ABS(CAST(actual_trips AS FLOAT64) - forecast_trips) / CAST(actual_trips AS FLOAT64)) AS mape_model
  FROM exp1_rows
  WHERE model_version = 'eval'
  HAVING COUNT(*) > 0
),
m_exp2 AS (
  SELECT
    COUNT(*) AS n,
    AVG(ABS(CAST(actual_trips AS FLOAT64) - forecast_trips)) AS mae_model,
    AVG(ABS(CAST(actual_trips AS FLOAT64) - CAST(baseline_trips AS FLOAT64))) AS mae_naive,
    (100.0 / COUNT(*)) * SUM(ABS(CAST(actual_trips AS FLOAT64) - forecast_trips) / CAST(actual_trips AS FLOAT64)) AS mape_model
  FROM exp2_rows
  HAVING COUNT(*) > 0
),
-- Recomposition of the recorded metrics from the gated rows. This block is a CHECK: it never feeds
-- the payload. Every value is compared to `frozen` in `verify` below.
recomputed AS (
  SELECT
    'exp1' AS experiment,
    m.n,
    m.mae_model,
    m.mae_naive,
    m.mae_model / m.mae_naive AS relative_mae,
    m.mape_model,
    m.mae_model / d.d AS mase_model,
    m.mae_naive / d.d AS mase_naive,
    d.d,
    d.lag_pairs
  FROM m_exp1 m CROSS JOIN d_exp1 d
  UNION ALL
  SELECT
    'exp2',
    m.n,
    m.mae_model,
    m.mae_naive,
    m.mae_model / m.mae_naive,
    m.mape_model,
    m.mae_model / d.d,
    m.mae_naive / d.d,
    d.d,
    d.lag_pairs
  FROM m_exp2 m CROSS JOIN d_exp2 d
),
-- The published figures, copied unchanged from the score jobs that emitted them. These constants
-- are the only numbers the metrics block can emit; the job_id is the producer, not the exporter.
frozen AS (
  SELECT
    'exp1' AS experiment,
    'fleetiq_20261206_132151_2ea011' AS job_id,
    CAST(84 AS INT64) AS n,
    23479.726183 AS mae_model,
    11958.690476 AS mae_naive,
    1.963403 AS relative_mae,
    3809.584089 AS mape_model,
    0.275682 AS mase_model,
    0.140410 AS mase_naive,
    85169.510007 AS d,
    CAST(1349 AS INT64) AS lag_pairs
  UNION ALL
  SELECT
    'exp2',
    'fleetiq_20261206_132256_94c337',
    CAST(28 AS INT64),
    15457.273323,
    16420.107143,
    0.941363,
    10571.780396,
    0.544104,
    0.577996,
    28408.694805,
    CAST(308 AS INT64)
),
verify AS (
  SELECT
    COUNT(*) AS bad,
    (SELECT COUNT(*) FROM recomputed) AS recomputed_rows
  FROM frozen f
  JOIN recomputed r USING (experiment)
  -- Every predicate is explicitly NULL-rejecting. SQL treats `NULL >= 0.0000005` and `NULL != n`
  -- as UNKNOWN, so a NULL metric would fall through a bare comparison and `bad` would stay 0:
  -- the export would publish a recorded score it never verified. `x IS NULL OR y IS NULL` before
  -- each comparison makes a missing value a counted mismatch, for every metric and both experiments.
  WHERE r.n IS NULL OR f.n IS NULL OR r.n != f.n
     OR r.mae_model IS NULL OR f.mae_model IS NULL OR ABS(r.mae_model - f.mae_model) >= 0.0000005
     OR r.mae_naive IS NULL OR f.mae_naive IS NULL OR ABS(r.mae_naive - f.mae_naive) >= 0.0000005
     OR r.relative_mae IS NULL OR f.relative_mae IS NULL OR ABS(r.relative_mae - f.relative_mae) >= 0.0000005
     OR r.mape_model IS NULL OR f.mape_model IS NULL OR ABS(r.mape_model - f.mape_model) >= 0.0000005
     OR r.mase_model IS NULL OR f.mase_model IS NULL OR ABS(r.mase_model - f.mase_model) >= 0.0000005
     OR r.mase_naive IS NULL OR f.mase_naive IS NULL OR ABS(r.mase_naive - f.mase_naive) >= 0.0000005
     OR r.d IS NULL OR f.d IS NULL OR ABS(r.d - f.d) >= 0.0000005
     OR r.lag_pairs IS NULL OR f.lag_pairs IS NULL OR r.lag_pairs != f.lag_pairs
)
SELECT TO_JSON_STRING(STRUCT(
  'fleetiq-analytics-2026.gold.forecast_daily + ML.FORECAST on gold.m_demand_daily_exp2' AS source,
  TRUE AS is_modelled,
  ['experiment', 'model_version', 'forecast_date', 'actual_trips', 'forecast_trips',
   'interval_lower', 'interval_upper', 'baseline_trips', 'is_modelled', 'model_job_id',
   'scoring_job_id'] AS fields,
  ARRAY(SELECT AS STRUCT
      s.experiment,
      s.model_version,
      CAST(s.forecast_date AS STRING) AS forecast_date,
      s.actual_trips,
      s.forecast_trips,
      s.interval_lower,
      s.interval_upper,
      s.baseline_trips,
      s.is_modelled,
      s.model_job_id,
      s.scoring_job_id
    FROM series s
    ORDER BY s.experiment, s.forecast_date, s.model_version) AS `rows`,
  ARRAY(SELECT AS STRUCT
      f.experiment,
      'recorded' AS source,
      f.job_id,
      CAST(f.n AS INT64) AS n_days,
      f.mae_model,
      f.mae_naive,
      f.relative_mae,
      f.mape_model,
      f.mase_model,
      f.mase_naive,
      f.d AS d_value,
      CAST(f.lag_pairs AS INT64) AS d_pairs,
      FALSE AS is_modelled
    FROM frozen f
    ORDER BY f.experiment) AS metrics,
  (SELECT AS STRUCT
      MAX(IF(experiment = 'exp1' AND model_version = 'eval', model_job_id, NULL)) AS exp1_eval,
      MAX(IF(experiment = 'exp1' AND model_version = 'live', model_job_id, NULL)) AS exp1_live,
      MAX(IF(experiment = 'exp2', model_job_id, NULL)) AS exp2
   FROM series) AS model_job_ids,
  (SELECT AS STRUCT
      MAX(IF(experiment = 'exp1' AND model_version = 'eval', NULLIF(scoring_job_id, ''), NULL)) AS exp1,
      MAX(IF(experiment = 'exp2', NULLIF(scoring_job_id, ''), NULL)) AS exp2
   FROM series) AS scoring_job_ids
)) AS payload
FROM verify v
CROSS JOIN exp2_gate g
CROSS JOIN series_counts sc
CROSS JOIN (SELECT SUM(n) AS bad FROM date_check) dc
WHERE v.bad = 0
  AND v.recomputed_rows = 2
  AND g.ok = 1
  AND sc.exp1_eval_n = 84
  AND sc.exp1_live_n = 14
  AND sc.exp2_n = 28
  AND dc.bad = 0
