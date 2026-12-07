-- pre-submission provenance read for A4. Returns the CURRENT creating job id of the eval model
-- from region-US.INFORMATION_SCHEMA.JOBS. A4 compares it to the id A2 recorded before scoring; a
-- recreated model has a different id and the scoring run is refused. No model is trained here.
SELECT
  destination_table.table_id AS model_name,
  job_id,
  CAST(creation_time AS STRING) AS created_at
FROM `fleetiq-analytics-2026.region-US.INFORMATION_SCHEMA.JOBS`
WHERE statement_type = 'CREATE_MODEL'
  AND destination_table.dataset_id = 'gold'
  AND destination_table.table_id = 'm_demand_daily_eval'
QUALIFY ROW_NUMBER() OVER (ORDER BY creation_time DESC, job_id DESC) = 1
