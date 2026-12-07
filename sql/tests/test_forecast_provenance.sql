-- test: every materialised forecast row carries the CREATE_MODEL job id of the model that made it,
-- AND each model's stored training body hashes to the approved body frozen below.
-- Recomputes, from region-US.INFORMATION_SCHEMA.JOBS, the one current job per model (the same
-- QUALIFY the materialisation uses), reads that job's stored `query`, strips the wrapper marker
-- line and hashes the body exactly as scripts/bq.ps1 does, then returns rows when:
--   * a stored body hash differs from the approved constant (a widened window, an added branch,
--     a changed date bound - any edit - changes the body and therefore the hash);
--   * the current CREATE_MODEL job id differs from the approved one (the model was recreated);
--   * a materialised row's id is NULL, is not the approved id, belongs to the other model, or is
--     not labelled modelled, or the table shape is other than 98 rows = 84 eval + 14 live.
--
-- FROZEN PROVENANCE CONSTANTS (SPEC-demand-forecast.md §Provenance). The hash is
-- sha256(UTF8(TrimEnd(body))) of the training file named, as scripts/bq.ps1 records it in
-- docs/costs/run-log.csv; the job id is the CREATE_MODEL job that stored that body. Changing a
-- training SQL requires deliberately updating its hash AND job id here, with the reason recorded -
-- never as a side effect of landing a query edit. Both were measured 2026-12-06: the stored body of
-- each job below hashed to its file (0aeab9cd..., 18a6b314...), so a body that keeps the old
-- predicate and appends `OR TRUE`, a UNION branch, or a later date bound no longer matches.
WITH approved AS (
  SELECT
    'eval' AS model_version,
    'm_demand_daily_eval' AS model_name,
    'fleetiq_20261206_105736_2cd3d4' AS job_id,
    '18a6b3142f53965bdf27b6ead91a87c89a0faeec6a25eae0d2c4aceceecd1b64' AS body_sha256
  UNION ALL
  SELECT
    'live',
    'm_demand_daily_live',
    'fleetiq_20261206_105809_7c6ae0',
    '0aeab9cd92567d04af385eb2d0702486ac82a2f8d5025caf9a2eb9ffb9d1b841'
),
model_jobs AS (
  SELECT
    destination_table.table_id AS model_name,
    job_id,
    query AS stored_query
  FROM `fleetiq-analytics-2026.region-US.INFORMATION_SCHEMA.JOBS`
  WHERE statement_type = 'CREATE_MODEL'
    AND destination_table.dataset_id = 'gold'
    AND destination_table.table_id IN ('m_demand_daily_eval', 'm_demand_daily_live')
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY destination_table.table_id
    ORDER BY creation_time DESC, job_id DESC
  ) = 1
),
current_models AS (
  SELECT
    model_name,
    job_id AS current_job_id,
    LOWER(TO_HEX(SHA256(CAST(
      RTRIM(REGEXP_REPLACE(stored_query, r'^[^\n]*\n', ''))
    AS BYTES)))) AS current_body_sha256
  FROM model_jobs
),
expected AS (
  SELECT
    a.model_version,
    a.model_name,
    a.job_id AS approved_job_id,
    a.body_sha256 AS approved_body_sha256,
    c.current_job_id,
    c.current_body_sha256
  FROM approved a
  LEFT JOIN current_models c USING (model_name)
),
forecast AS (
  SELECT model_version, model_job_id, is_modelled
  FROM `fleetiq-analytics-2026.gold.forecast_daily`
),
shape AS (
  SELECT
    COUNT(*) AS n,
    COUNTIF(model_version = 'eval') AS n_eval,
    COUNTIF(model_version = 'live') AS n_live,
    COUNTIF(is_modelled IS NOT TRUE) AS n_unlabelled
  FROM forecast
),
version_counts AS (
  SELECT
    a.model_version,
    COUNT(c.current_job_id) AS model_jobs_found
  FROM approved a
  LEFT JOIN current_models c USING (model_name)
  GROUP BY a.model_version
)
SELECT 'row_shape' AS problem,
       CONCAT('rows=', CAST(n AS STRING),
              ' eval=', CAST(n_eval AS STRING),
              ' live=', CAST(n_live AS STRING),
              ' unlabelled=', CAST(n_unlabelled AS STRING)) AS detail
FROM shape
WHERE n != 98 OR n_eval != 84 OR n_live != 14 OR n_unlabelled > 0
UNION ALL
SELECT 'model_job_count', CONCAT(model_version, ' jobs=', CAST(model_jobs_found AS STRING))
FROM version_counts
WHERE model_jobs_found != 1
UNION ALL
SELECT 'model_body_hash_mismatch',
       CONCAT(model_version,
              ' approved=', approved_body_sha256,
              ' current=', IFNULL(current_body_sha256, 'NULL'))
FROM expected
WHERE current_body_sha256 IS NULL
   OR current_body_sha256 != approved_body_sha256
UNION ALL
SELECT 'model_job_id_not_approved',
       CONCAT(model_version,
              ' approved=', approved_job_id,
              ' current=', IFNULL(current_job_id, 'NULL'))
FROM expected
WHERE current_job_id IS NOT NULL
  AND current_job_id != approved_job_id
UNION ALL
SELECT 'model_job_id_null', CONCAT(model_version, ' rows=', CAST(COUNT(*) AS STRING))
FROM forecast
WHERE model_job_id IS NULL
GROUP BY model_version
UNION ALL
SELECT 'model_job_id_not_approved_in_row', CONCAT(model_version, ':', model_job_id)
FROM forecast
WHERE model_job_id IS NOT NULL
  AND model_job_id NOT IN (SELECT approved_job_id FROM expected)
UNION ALL
SELECT 'model_job_id_wrong_model', CONCAT(f.model_version, ' row_names=', f.model_version, ' job_names=', e.model_version)
FROM forecast f
JOIN expected e ON f.model_job_id = e.approved_job_id
WHERE f.model_version != e.model_version
ORDER BY problem, detail;
