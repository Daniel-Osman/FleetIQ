-- negative proof: a 98-row copy of gold.forecast_daily with three deliberate mutations, so the
-- calendar test, the value test and the band-endpoint eval must each return rows against it.
-- Mutations: one holdout date moved +1 day, one eval actual_trips set to 0, one interval_upper NULL.
-- Expires in 3 hours; the drop file removes it and bq show proves its absence.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.bench.forecast_scratch`
OPTIONS (expiration_timestamp = TIMESTAMP_ADD(CURRENT_TIMESTAMP(), INTERVAL 3 HOUR))
AS
SELECT * REPLACE (
  CASE WHEN model_version = 'eval' AND forecast_date = DATE '2022-09-15'
       THEN DATE_ADD(forecast_date, INTERVAL 1 DAY)
       ELSE forecast_date END AS forecast_date,
  CASE WHEN model_version = 'eval' AND forecast_date = DATE '2022-09-20'
       THEN 0
       ELSE actual_trips END AS actual_trips,
  CASE WHEN model_version = 'eval' AND forecast_date = DATE '2022-09-25'
       THEN CAST(NULL AS FLOAT64)
       ELSE interval_upper END AS interval_upper
)
FROM `fleetiq-analytics-2026.gold.forecast_daily`
